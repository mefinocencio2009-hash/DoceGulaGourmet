# setup-etapa4.ps1 - Etapa 4: Catalogo + Carrinho + Checkout + Pedidos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

New-File "src/controllers/orderController.js" @'
import db from '../config/db.js';

const TAXA_ENTREGA = Number(process.env.TAXA_ENTREGA || 5);
const STATUS_VALIDOS = ['PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO'];
const FORMAS_PGTO = ['pix','dinheiro','cartao_entrega'];
const TIPOS_ENTREGA = ['entrega','retirada'];

const criarPedidoTx = db.transaction((cliente_id, payload) => {
  const { itens, tipo_entrega, forma_pagamento, endereco, observacao } = payload;

  if (!Array.isArray(itens) || itens.length === 0) {
    throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  }
  if (!FORMAS_PGTO.includes(forma_pagamento)) {
    throw { status: 400, message: 'Forma de pagamento invalida' };
  }
  if (!TIPOS_ENTREGA.includes(tipo_entrega)) {
    throw { status: 400, message: 'Tipo de entrega invalido' };
  }
  if (tipo_entrega === 'entrega') {
    if (!endereco || !endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
      throw { status: 400, message: 'Endereco completo e obrigatorio para entrega' };
    }
  }

  let total = 0;
  const processados = [];

  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) {
      throw { status: 400, message: 'Quantidade invalida' };
    }
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) {
      throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };
    }
    const subtotal = produto.preco * qtd;
    total += subtotal;
    processados.push({
      produto_id: produto.id,
      produto_nome: produto.nome,
      preco_unitario: produto.preco,
      quantidade: qtd,
      subtotal,
      observacao: item.observacao || null
    });
  }

  const taxa = tipo_entrega === 'entrega' ? TAXA_ENTREGA : 0;
  total += taxa;

  const info = db.prepare(
    'INSERT INTO orders (cliente_id, status, total, taxa_entrega, desconto, forma_pagamento, tipo_entrega, ' +
    'endereco_rua, endereco_numero, endereco_bairro, endereco_cidade, endereco_cep, endereco_complemento, observacao) ' +
    "VALUES (?, 'PENDENTE', ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).run(
    cliente_id, total, taxa, forma_pagamento, tipo_entrega,
    endereco?.rua || null, endereco?.numero || null, endereco?.bairro || null,
    endereco?.cidade || null, endereco?.cep || null, endereco?.complemento || null,
    observacao || null
  );

  const pedido_id = info.lastInsertRowid;
  const stmtItem = db.prepare(
    'INSERT INTO order_items (pedido_id, produto_id, produto_nome, preco_unitario, quantidade, subtotal, observacao) ' +
    'VALUES (?, ?, ?, ?, ?, ?, ?)'
  );
  const stmtEstoque = db.prepare('UPDATE products SET estoque = estoque - ? WHERE id = ?');

  for (const it of processados) {
    stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
  return pedido_id;
});

function buscarCompleto(id) {
  const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
  if (!pedido) return null;
  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  return Object.assign({}, pedido, { itens });
}

export function criar(req, res, next) {
  try {
    const id = criarPedidoTx(req.user.id, req.body || {});
    res.status(201).json({ pedido: buscarCompleto(id) });
  } catch (err) {
    if (err.status) return res.status(err.status).json({ erro: err.message });
    next(err);
  }
}

export function listarMeus(req, res) {
  const pedidos = db.prepare('SELECT * FROM orders WHERE cliente_id = ? ORDER BY criado_em DESC').all(req.user.id);
  res.json({ pedidos });
}

export function buscarPorId(req, res) {
  const pedido = buscarCompleto(req.params.id);
  if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
  if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) {
    return res.status(403).json({ erro: 'Acesso negado' });
  }
  res.json({ pedido });
}

export function listarTodos(req, res) {
  const { status } = req.query;
  let sql = 'SELECT * FROM orders';
  const params = [];
  if (status) { sql += ' WHERE status = ?'; params.push(status); }
  sql += ' ORDER BY criado_em DESC LIMIT 200';
  res.json({ pedidos: db.prepare(sql).all(...params) });
}

export function atualizarStatus(req, res, next) {
  try {
    const { id } = req.params;
    const { status } = req.body || {};
    if (!STATUS_VALIDOS.includes(status)) return res.status(400).json({ erro: 'Status invalido' });
    const pedido = db.prepare('SELECT id FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);
    res.json({ id: Number(id), status });
  } catch (err) { next(err); }
}

export function cancelar(req, res, next) {
  try {
    const { id } = req.params;
    const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) {
      return res.status(403).json({ erro: 'Acesso negado' });
    }
    if (['ENTREGUE','CANCELADO','SAIU_ENTREGA'].includes(pedido.status)) {
      return res.status(400).json({ erro: 'Pedido nao pode ser cancelado neste status' });
    }
    const tx = db.transaction(() => {
      const itens = db.prepare('SELECT produto_id, quantidade FROM order_items WHERE pedido_id = ?').all(id);
      const stmt = db.prepare('UPDATE products SET estoque = estoque + ? WHERE id = ? AND ativo = 1');
      for (const it of itens) if (it.produto_id) stmt.run(it.quantidade, it.produto_id);
      db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run('CANCELADO', id);
    });
    tx();
    res.json({ id: Number(id), status: 'CANCELADO' });
  } catch (err) { next(err); }
}
'@

New-File "src/routes/orders.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { criar, listarMeus, buscarPorId, listarTodos, atualizarStatus, cancelar } from '../controllers/orderController.js';

const router = Router();

router.post('/', autenticar, criar);
router.get('/meus', autenticar, listarMeus);
router.get('/', autenticar, autorizarAdmin, listarTodos);
router.get('/:id', autenticar, buscarPorId);
router.patch('/:id/status', autenticar, autorizarAdmin, atualizarStatus);
router.patch('/:id/cancelar', autenticar, cancelar);

export default router;
'@

New-File "src/server.js" @'
import 'dotenv/config';
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import './config/db.js';
import { globalLimiter } from './middleware/rateLimit.js';
import { notFound, errorHandler } from './middleware/errorHandler.js';
import authRoutes from './routes/auth.js';
import categoryRoutes from './routes/categories.js';
import productRoutes from './routes/products.js';
import orderRoutes from './routes/orders.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;

app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  }
}));

app.use(cors({
  origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true,
  credentials: true
}));

app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);
app.use('/api/categorias', categoryRoutes);
app.use('/api/produtos', productRoutes);
app.use('/api/pedidos', orderRoutes);

app.use(express.static(join(__dirname, '..', 'public')));

app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', servico: 'Doce Gula API', versao: '1.0.0', ambiente: process.env.NODE_ENV || 'development', timestamp: new Date().toISOString() });
});

app.get('/', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'index.html')));
app.get('/checkout.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'checkout.html')));
app.get('/pedido.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'pedido.html')));

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/api/health`);
});
'@

New-File "public/js/api.js" @'
const API_BASE = '/api';

function getToken() { return localStorage.getItem('token'); }
function setToken(t) { localStorage.setItem('token', t); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function setUsuario(u) { localStorage.setItem('usuario', JSON.stringify(u)); }
function logout() { localStorage.removeItem('token'); localStorage.removeItem('usuario'); }

async function apiFetch(path, options = {}) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch(API_BASE + path, Object.assign({}, options, { headers }));
  let data = null;
  const ct = res.headers.get('content-type') || '';
  if (ct.includes('application/json')) data = await res.json();
  if (!res.ok) throw new Error((data && data.erro) || ('Erro ' + res.status));
  return data;
}

function toast(mensagem, tipo) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
'@

New-File "public/js/carrinho.js" @'
const carrinho = {
  _chave: 'carrinho',
  itens() { try { return JSON.parse(localStorage.getItem(this._chave) || '[]'); } catch { return []; } },
  salvar(itens) { localStorage.setItem(this._chave, JSON.stringify(itens)); this.atualizarUI(); },
  adicionar(produto, qtd) {
    qtd = qtd || 1;
    const itens = this.itens();
    const idx = itens.findIndex(i => i.produto_id === produto.id);
    if (idx >= 0) itens[idx].quantidade += qtd;
    else itens.push({ produto_id: produto.id, nome: produto.nome, preco: produto.preco, imagem_url: produto.imagem_url, quantidade: qtd, observacao: '' });
    this.salvar(itens);
  },
  remover(id) { this.salvar(this.itens().filter(i => i.produto_id !== id)); },
  alterarQtd(id, qtd) {
    if (qtd <= 0) return this.remover(id);
    const itens = this.itens();
    const it = itens.find(i => i.produto_id === id);
    if (it) { it.quantidade = qtd; this.salvar(itens); }
  },
  total() { return this.itens().reduce((a, i) => a + i.preco * i.quantidade, 0); },
  limpar() { localStorage.removeItem(this._chave); this.atualizarUI(); },
  atualizarUI() {
    const cont = document.getElementById('carrinho-contador');
    if (cont) {
      const q = this.itens().reduce((a, i) => a + i.quantidade, 0);
      cont.textContent = q;
      cont.classList.toggle('hidden', q === 0);
    }
    const totalEl = document.getElementById('carrinho-total');
    if (totalEl) totalEl.textContent = 'R$ ' + this.total().toFixed(2).replace('.', ',');
    const lista = document.getElementById('carrinho-itens');
    if (lista) this.renderItens(lista);
  },
  renderItens(container) {
    const itens = this.itens();
    if (itens.length === 0) { container.innerHTML = '<p class="carrinho-vazio">Seu carrinho ta vazio</p>'; return; }
    container.innerHTML = itens.map(item => `
      <div class="item-carrinho">
        <div class="item-info">
          <strong>${item.nome}</strong>
          <p>R$ ${item.preco.toFixed(2).replace('.', ',')}</p>
          <div class="qtd-controle">
            <button onclick="carrinho.alterarQtd(${item.produto_id}, ${item.quantidade - 1})">-</button>
            <span>${item.quantidade}</span>
            <button onclick="carrinho.alterarQtd(${item.produto_id}, ${item.quantidade + 1})">+</button>
          </div>
        </div>
        <div class="item-total">
          <strong>R$ ${(item.preco * item.quantidade).toFixed(2).replace('.', ',')}</strong>
          <button class="btn-remover" onclick="carrinho.remover(${item.produto_id})">Remover</button>
        </div>
      </div>
    `).join('');
  }
};
'@

New-File "public/js/app.js" @'
let categoriasCache = [];
let categoriaAtiva = null;
let buscaAtual = '';

async function carregarCategorias() {
  try {
    const data = await apiFetch('/categorias');
    categoriasCache = data.categorias;
    renderizarCategorias();
  } catch (e) { console.error(e); }
}

function renderizarCategorias() {
  const el = document.getElementById('categorias');
  if (!el) return;
  el.innerHTML = '<button class="pill ' + (categoriaAtiva === null ? 'active' : '') + '" data-cat="">Todas</button>' +
    categoriasCache.map(c => '<button class="pill ' + (categoriaAtiva === c.id ? 'active' : '') + '" data-cat="' + c.id + '">' + c.nome + '</button>').join('');
  el.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => {
      const v = btn.dataset.cat;
      categoriaAtiva = v === '' ? null : Number(v);
      renderizarCategorias();
      carregarProdutos();
    });
  });
}

async function carregarProdutos() {
  const container = document.getElementById('produtos');
  if (!container) return;
  container.innerHTML = '<p class="loading">Carregando...</p>';
  try {
    let qs = '?';
    if (categoriaAtiva) qs += 'categoria_id=' + categoriaAtiva + '&';
    if (buscaAtual) qs += 'busca=' + encodeURIComponent(buscaAtual);
    const data = await apiFetch('/produtos' + qs);
    if (data.produtos.length === 0) { container.innerHTML = '<p class="carrinho-vazio">Nenhum produto encontrado.</p>'; return; }
    container.innerHTML = data.produtos.map(p => `
      <div class="produto-card">
        <div class="produto-img" ${p.imagem_url ? 'style="background-image:url(\'' + p.imagem_url + '\')"' : ''}>
          ${p.imagem_url ? '' : '<span class="produto-img-placeholder">DG</span>'}
        </div>
        <div class="produto-body">
          <h3>${p.nome}</h3>
          <p class="produto-desc">${p.descricao || ''}</p>
          <div class="produto-footer">
            <strong class="produto-preco">R$ ${p.preco.toFixed(2).replace('.', ',')}</strong>
            ${p.estoque > 0 ? '<button class="btn btn-primario btn-sm" data-add="' + p.id + '">+ Adicionar</button>' : '<span class="esgotado">Esgotado</span>'}
          </div>
        </div>
      </div>
    `).join('');
    container.querySelectorAll('[data-add]').forEach(btn => {
      btn.addEventListener('click', () => {
        const id = Number(btn.dataset.add);
        const prod = data.produtos.find(x => x.id === id);
        if (prod) { carrinho.adicionar(prod); toast(prod.nome + ' adicionado!'); }
      });
    });
  } catch (e) { container.innerHTML = '<p class="carrinho-vazio">Erro: ' + e.message + '</p>'; }
}

function configurarHeader() {
  const usuario = getUsuario();
  const nomeEl = document.getElementById('usuario-nome');
  const btnLogin = document.getElementById('btn-login');
  if (usuario) {
    nomeEl.textContent = 'Ola, ' + usuario.nome.split(' ')[0] + '!';
    btnLogin.textContent = 'Sair';
    btnLogin.onclick = () => { logout(); location.reload(); };
  } else {
    nomeEl.textContent = '';
    btnLogin.textContent = 'Entrar';
    btnLogin.onclick = () => document.getElementById('login-modal').classList.remove('hidden');
  }
}

function configurarCarrinho() {
  const drawer = document.getElementById('carrinho-drawer');
  const overlay = document.getElementById('carrinho-overlay');
  const abrir = () => { drawer.classList.remove('hidden'); overlay.classList.remove('hidden'); carrinho.atualizarUI(); };
  const fechar = () => { drawer.classList.add('hidden'); overlay.classList.add('hidden'); };
  document.getElementById('btn-carrinho').onclick = abrir;
  document.getElementById('fechar-carrinho').onclick = fechar;
  overlay.onclick = fechar;
  document.getElementById('btn-finalizar').onclick = () => {
    if (carrinho.itens().length === 0) return toast('Carrinho vazio', 'erro');
    if (!getUsuario()) { toast('Faca login primeiro', 'erro'); return; }
    location.href = '/checkout.html';
  };
  carrinho.atualizarUI();
}

function configurarLogin() {
  const modal = document.getElementById('login-modal');
  const formLogin = document.getElementById('form-login');
  const formCad = document.getElementById('form-cadastro');
  const titulo = document.getElementById('login-titulo');
  const toggle = document.getElementById('toggle-cadastro');

  document.getElementById('fechar-login').onclick = () => modal.classList.add('hidden');

  let mostrandoCad = false;
  toggle.addEventListener('click', (e) => {
    e.preventDefault();
    mostrandoCad = !mostrandoCad;
    formLogin.classList.toggle('hidden', mostrandoCad);
    formCad.classList.toggle('hidden', !mostrandoCad);
    titulo.textContent = mostrandoCad ? 'Cadastrar' : 'Entrar';
    toggle.textContent = mostrandoCad ? 'Ja tem conta? Entrar' : 'Nao tem conta? Cadastre-se';
  });

  formLogin.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const data = await apiFetch('/auth/login', { method: 'POST', body: { email: document.getElementById('login-email').value, senha: document.getElementById('login-senha').value } });
      setToken(data.token); setUsuario(data.user);
      modal.classList.add('hidden');
      configurarHeader();
      toast('Bem-vindo, ' + data.user.nome.split(' ')[0] + '!');
    } catch (e) { toast(e.message, 'erro'); }
  });

  formCad.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const data = await apiFetch('/auth/register', { method: 'POST', body: {
        nome: document.getElementById('cad-nome').value,
        email: document.getElementById('cad-email').value,
        telefone: document.getElementById('cad-telefone').value,
        senha: document.getElementById('cad-senha').value
      }});
      setToken(data.token); setUsuario(data.user);
      modal.classList.add('hidden');
      configurarHeader();
      toast('Cadastro feito!');
    } catch (e) { toast(e.message, 'erro'); }
  });
}

document.addEventListener('DOMContentLoaded', () => {
  configurarHeader();
  configurarCarrinho();
  configurarLogin();
  carregarCategorias();
  carregarProdutos();
  const busca = document.getElementById('busca');
  if (busca) {
    let t;
    busca.addEventListener('input', () => {
      clearTimeout(t);
      t = setTimeout(() => { buscaAtual = busca.value.trim(); carregarProdutos(); }, 300);
    });
  }
  if (new URLSearchParams(location.search).get('login') === '1') {
    document.getElementById('login-modal').classList.remove('hidden');
  }
});
'@

New-File "public/js/checkout.js" @'
const TAXA_ENTREGA = 5.00;

function renderizarResumo() {
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }
  const container = document.getElementById('resumo-itens');
  container.innerHTML = itens.map(i =>
    '<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.nome + '</span><strong>R$ ' + (i.preco * i.quantidade).toFixed(2).replace('.', ',') + '</strong></div>'
  ).join('');
  const subtotal = carrinho.total();
  const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
  const taxa = tipo === 'entrega' ? TAXA_ENTREGA : 0;
  document.getElementById('resumo-subtotal').textContent = 'R$ ' + subtotal.toFixed(2).replace('.', ',');
  document.getElementById('resumo-taxa').textContent = 'R$ ' + taxa.toFixed(2).replace('.', ',');
  document.getElementById('resumo-total').textContent = 'R$ ' + (subtotal + taxa).toFixed(2).replace('.', ',');
}

document.addEventListener('DOMContentLoaded', () => {
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  renderizarResumo();

  document.querySelectorAll('input[name="tipo_entrega"]').forEach(input => {
    input.addEventListener('change', () => {
      const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
      document.getElementById('fieldset-endereco').style.display = tipo === 'entrega' ? '' : 'none';
      renderizarResumo();
    });
  });

  document.getElementById('btn-confirmar').addEventListener('click', async () => {
    const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
    const forma = document.querySelector('input[name="forma_pagamento"]:checked').value;
    const itens = carrinho.itens().map(i => ({ produto_id: i.produto_id, quantidade: i.quantidade, observacao: i.observacao || '' }));
    const body = { itens, tipo_entrega: tipo, forma_pagamento: forma, observacao: document.getElementById('observacao').value.trim() || null };

    if (tipo === 'entrega') {
      const endereco = {
        rua: document.getElementById('rua').value.trim(),
        numero: document.getElementById('numero').value.trim(),
        complemento: document.getElementById('complemento').value.trim(),
        bairro: document.getElementById('bairro').value.trim(),
        cidade: document.getElementById('cidade').value.trim(),
        cep: document.getElementById('cep').value.trim()
      };
      if (!endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
        return toast('Preencha todos os campos do endereco', 'erro');
      }
      body.endereco = endereco;
    }

    const btn = document.getElementById('btn-confirmar');
    btn.disabled = true; btn.textContent = 'Enviando...';
    try {
      const data = await apiFetch('/pedidos', { method: 'POST', body });
      carrinho.limpar();
      location.href = '/pedido.html?id=' + data.pedido.id;
    } catch (e) {
      toast(e.message, 'erro');
      btn.disabled = false; btn.textContent = 'Confirmar pedido';
    }
  });
});
'@

New-File "public/js/pedido.js" @'
const STEPS = [
  { key: 'PENDENTE', label: 'Recebido', icon: '1' },
  { key: 'CONFIRMADO', label: 'Confirmado', icon: '2' },
  { key: 'EM_PREPARO', label: 'Em preparo', icon: '3' },
  { key: 'PRONTO', label: 'Pronto', icon: '4' },
  { key: 'SAIU_ENTREGA', label: 'Saiu p/ entrega', icon: '5' },
  { key: 'ENTREGUE', label: 'Entregue', icon: '6' }
];

async function carregarPedido() {
  const id = new URLSearchParams(location.search).get('id');
  if (!id) { location.href = '/'; return; }
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  try {
    const data = await apiFetch('/pedidos/' + id);
    const p = data.pedido;
    document.getElementById('pedido-titulo').textContent = 'Pedido #' + p.id;
    const idx = STEPS.findIndex(s => s.key === p.status);
    document.getElementById('pedido-status').innerHTML = STEPS.map((s, i) =>
      '<div class="step ' + (i <= idx ? 'concluido' : '') + ' ' + (i === idx ? 'atual' : '') + '"><div class="step-icon">' + s.icon + '</div><div class="step-label">' + s.label + '</div></div>'
    ).join('');
    const itens = p.itens.map(i =>
      '<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>R$ ' + i.subtotal.toFixed(2).replace('.', ',') + '</strong></div>'
    ).join('');
    document.getElementById('pedido-resumo').innerHTML =
      '<h2>Resumo</h2>' + itens +
      '<hr><div class="resumo-linha"><span>Taxa de entrega</span><span>R$ ' + p.taxa_entrega.toFixed(2).replace('.', ',') + '</span></div>' +
      '<div class="resumo-linha total"><span>Total</span><strong>R$ ' + p.total.toFixed(2).replace('.', ',') + '</strong></div>';
  } catch (e) { toast(e.message, 'erro'); }
}

document.addEventListener('DOMContentLoaded', carregarPedido);
'@

New-File "public/index.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Doce Gula - Lanches e Doces</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <nav class="header-nav">
        <span id="usuario-nome" class="usuario-nome"></span>
        <button id="btn-login" class="btn btn-ghost">Entrar</button>
        <button id="btn-carrinho" class="btn btn-carrinho">Carrinho <span id="carrinho-contador" class="contador hidden">0</span></button>
      </nav>
    </div>
  </header>

  <section class="hero-section">
    <div class="container hero-conteudo">
      <span class="badge">Artesanal</span>
      <h1>Bateu a gula?<br>A gente resolve.</h1>
      <p>Lanches, doces e bebidas feitos com carinho, entregues rapidinho.</p>
      <a href="#cardapio" class="btn btn-primario">Ver cardapio</a>
    </div>
  </section>

  <section id="cardapio" class="cardapio-section">
    <div class="container">
      <h2 class="section-title">Cardapio</h2>
      <div class="filtros">
        <input type="text" id="busca" placeholder="Buscar produto..." class="input-busca">
      </div>
      <div id="categorias" class="categorias-pills"></div>
      <div id="produtos" class="produtos-grid">
        <p class="loading">Carregando produtos...</p>
      </div>
    </div>
  </section>

  <div id="carrinho-overlay" class="drawer-overlay hidden"></div>
  <aside id="carrinho-drawer" class="drawer hidden">
    <header class="drawer-header">
      <h2>Seu carrinho</h2>
      <button id="fechar-carrinho" class="btn-fechar">X</button>
    </header>
    <div id="carrinho-itens" class="drawer-itens"></div>
    <footer class="drawer-footer">
      <div class="total-linha"><span>Total</span><strong id="carrinho-total">R$ 0,00</strong></div>
      <button id="btn-finalizar" class="btn btn-primario btn-block">Finalizar pedido</button>
    </footer>
  </aside>

  <div id="login-modal" class="modal-overlay hidden">
    <div class="modal">
      <button id="fechar-login" class="btn-fechar modal-fechar">X</button>
      <h2 id="login-titulo">Entrar</h2>
      <form id="form-login" class="form">
        <label>Email <input type="email" id="login-email" required></label>
        <label>Senha <input type="password" id="login-senha" required></label>
        <button type="submit" class="btn btn-primario btn-block">Entrar</button>
      </form>
      <form id="form-cadastro" class="form hidden">
        <label>Nome <input type="text" id="cad-nome" required></label>
        <label>Email <input type="email" id="cad-email" required></label>
        <label>Telefone <input type="tel" id="cad-telefone"></label>
        <label>Senha <input type="password" id="cad-senha" required minlength="6"></label>
        <button type="submit" class="btn btn-primario btn-block">Cadastrar</button>
      </form>
      <p class="login-toggle"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a></p>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/app.js"></script>
</body>
</html>
'@

New-File "public/checkout.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Checkout - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <a href="/" class="btn btn-ghost">Voltar</a>
    </div>
  </header>

  <main class="container checkout-main">
    <h1>Finalizar pedido</h1>
    <div class="checkout-grid">
      <section class="checkout-form-col">
        <form id="form-pedido" class="form" onsubmit="return false;">
          <fieldset>
            <legend>Como voce quer receber?</legend>
            <label class="radio-card"><input type="radio" name="tipo_entrega" value="entrega" checked><span>Entrega</span></label>
            <label class="radio-card"><input type="radio" name="tipo_entrega" value="retirada"><span>Retirada na loja</span></label>
          </fieldset>

          <fieldset id="fieldset-endereco">
            <legend>Endereco de entrega</legend>
            <label>Rua <input type="text" id="rua" required></label>
            <div class="row">
              <label>Numero <input type="text" id="numero" required></label>
              <label>Complemento <input type="text" id="complemento"></label>
            </div>
            <label>Bairro <input type="text" id="bairro" required></label>
            <div class="row">
              <label>Cidade <input type="text" id="cidade" required></label>
              <label>CEP <input type="text" id="cep" required></label>
            </div>
          </fieldset>

          <fieldset>
            <legend>Forma de pagamento</legend>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="pix" checked><span>Pix</span></label>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="dinheiro"><span>Dinheiro na entrega</span></label>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="cartao_entrega"><span>Cartao na entrega</span></label>
          </fieldset>

          <label>Observacao geral <textarea id="observacao" rows="3" placeholder="Ex: troco para R$ 50"></textarea></label>
        </form>
      </section>

      <aside class="checkout-resumo-col">
        <div class="resumo-card">
          <h2>Seu pedido</h2>
          <div id="resumo-itens"></div>
          <hr>
          <div class="resumo-linha"><span>Subtotal</span><span id="resumo-subtotal">R$ 0,00</span></div>
          <div class="resumo-linha"><span>Taxa de entrega</span><span id="resumo-taxa">R$ 5,00</span></div>
          <div class="resumo-linha total"><span>Total</span><strong id="resumo-total">R$ 0,00</strong></div>
          <button id="btn-confirmar" class="btn btn-primario btn-block">Confirmar pedido</button>
        </div>
      </aside>
    </div>
  </main>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/checkout.js"></script>
</body>
</html>
'@

New-File "public/pedido.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Pedido - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
    </div>
  </header>

  <main class="container pedido-main">
    <h1 id="pedido-titulo">Pedido</h1>
    <div id="pedido-status" class="status-timeline"></div>
    <div id="pedido-resumo" class="resumo-card"></div>
    <a href="/" class="btn btn-secundario">Voltar ao cardapio</a>
  </main>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/api.js"></script>
  <script src="/js/pedido.js"></script>
</body>
</html>
'@

New-File "public/css/style.css" @'
:root {
  --primaria: #C9184A;
  --primaria-escura: #8B0F33;
  --secundaria: #E8892F;
  --acento: #FFC43D;
  --fundo: #FFF7EF;
  --texto: #2E1A16;
  --texto-secundario: #8A6F68;
  --borda: rgba(46,26,22,0.08);
  --sombra: 0 4px 16px rgba(46,26,22,0.08);
  --sombra-forte: 0 12px 32px rgba(46,26,22,0.16);
}

* { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: Inter, system-ui, sans-serif; background: var(--fundo); color: var(--texto); min-height: 100vh; line-height: 1.5; }
a { color: inherit; text-decoration: none; }
button { font-family: inherit; cursor: pointer; border: none; background: none; }
img { max-width: 100%; display: block; }
.hidden { display: none !important; }

.container { max-width: 1200px; margin: 0 auto; padding: 0 1.25rem; }

.btn { display: inline-flex; align-items: center; justify-content: center; gap: .5rem; padding: .75rem 1.4rem; border-radius: 999px; font-weight: 600; font-size: .95rem; transition: transform .15s, background .15s, color .15s, opacity .15s; white-space: nowrap; }
.btn:disabled { opacity: .6; cursor: not-allowed; }
.btn-primario { background: var(--primaria); color: white; }
.btn-primario:hover:not(:disabled) { background: var(--primaria-escura); transform: translateY(-1px); }
.btn-secundario { border: 2px solid var(--primaria); color: var(--primaria); }
.btn-secundario:hover { background: var(--primaria); color: white; }
.btn-ghost { color: var(--texto); padding: .5rem 1rem; border-radius: 999px; font-weight: 500; }
.btn-ghost:hover { background: rgba(0,0,0,.05); }
.btn-carrinho { background: var(--texto); color: white; padding: .6rem 1rem; position: relative; }
.btn-carrinho:hover { background: #1a0f0d; }
.btn-sm { padding: .5rem 1rem; font-size: .85rem; }
.btn-block { width: 100%; }
.contador { display: inline-block; background: var(--primaria); color: white; border-radius: 999px; font-size: .75rem; padding: .1rem .45rem; font-weight: 700; margin-left: .25rem; }

/* Header */
.site-header { background: rgba(255,247,239,.92); backdrop-filter: blur(8px); border-bottom: 1px solid var(--borda); position: sticky; top: 0; z-index: 50; }
.header-inner { display: flex; justify-content: space-between; align-items: center; padding: 1rem 1.25rem; }
.logo { font-family: Fraunces, serif; font-weight: 900; font-size: 1.6rem; color: var(--primaria); letter-spacing: -0.02em; }
.header-nav { display: flex; align-items: center; gap: .75rem; }
.usuario-nome { font-size: .9rem; color: var(--texto-secundario); }

/* Hero */
.hero-section { padding: 4rem 0 3rem; text-align: center; background: linear-gradient(180deg, var(--fundo) 0%, rgba(255,196,61,.08) 100%); }
.badge { display: inline-block; background: var(--acento); color: var(--texto); font-size: .75rem; font-weight: 700; padding: .35rem 1rem; border-radius: 999px; letter-spacing: .08em; text-transform: uppercase; margin-bottom: 1.25rem; }
.hero-section h1 { font-family: Fraunces, serif; font-size: clamp(2.2rem, 6vw, 4rem); font-weight: 900; color: var(--primaria); line-height: 1.05; margin-bottom: 1rem; }
.hero-section p { color: var(--texto-secundario); font-size: 1.1rem; margin-bottom: 2rem; max-width: 480px; margin-left: auto; margin-right: auto; }

/* Catalogo */
.cardapio-section { padding: 3rem 0 5rem; }
.section-title { font-family: Fraunces, serif; font-size: 2rem; font-weight: 900; color: var(--texto); margin-bottom: 1.5rem; }
.filtros { margin-bottom: 1rem; }
.input-busca { width: 100%; max-width: 420px; padding: .75rem 1.1rem; border-radius: 999px; border: 1px solid var(--borda); background: white; font-family: inherit; font-size: .95rem; }
.input-busca:focus { outline: 2px solid var(--primaria); border-color: transparent; }
.categorias-pills { display: flex; gap: .5rem; flex-wrap: wrap; margin-bottom: 2rem; }
.pill { padding: .5rem 1rem; border-radius: 999px; background: white; border: 1px solid var(--borda); font-size: .85rem; font-weight: 600; color: var(--texto-secundario); transition: all .15s; }
.pill:hover { border-color: var(--primaria); color: var(--primaria); }
.pill.active { background: var(--primaria); color: white; border-color: var(--primaria); }

.produtos-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 1.25rem; }
.produto-card { background: white; border-radius: 16px; overflow: hidden; box-shadow: var(--sombra); transition: transform .2s, box-shadow .2s; display: flex; flex-direction: column; }
.produto-card:hover { transform: translateY(-3px); box-shadow: var(--sombra-forte); }
.produto-img { aspect-ratio: 4/3; background: linear-gradient(135deg, #FFE4C4, #FFC9D9); background-size: cover; background-position: center; display: flex; align-items: center; justify-content: center; }
.produto-img-placeholder { font-family: Fraunces, serif; font-size: 3rem; font-weight: 900; color: var(--primaria); opacity: .5; }
.produto-body { padding: 1rem; display: flex; flex-direction: column; flex: 1; }
.produto-body h3 { font-size: 1.05rem; font-weight: 700; margin-bottom: .3rem; }
.produto-desc { font-size: .85rem; color: var(--texto-secundario); margin-bottom: 1rem; flex: 1; }
.produto-footer { display: flex; justify-content: space-between; align-items: center; gap: .5rem; }
.produto-preco { color: var(--secundaria); font-size: 1.1rem; font-weight: 700; }
.esgotado { font-size: .8rem; color: var(--texto-secundario); text-transform: uppercase; letter-spacing: .05em; font-weight: 600; }
.loading, .carrinho-vazio { color: var(--texto-secundario); text-align: center; padding: 2rem; grid-column: 1 / -1; }

/* Drawer carrinho */
.drawer-overlay { position: fixed; inset: 0; background: rgba(46,26,22,.5); z-index: 90; }
.drawer { position: fixed; top: 0; right: 0; bottom: 0; width: min(420px, 100vw); background: var(--fundo); z-index: 100; display: flex; flex-direction: column; box-shadow: -8px 0 32px rgba(0,0,0,.2); }
.drawer-header { display: flex; justify-content: space-between; align-items: center; padding: 1.25rem; border-bottom: 1px solid var(--borda); }
.drawer-header h2 { font-family: Fraunces, serif; font-size: 1.5rem; }
.btn-fechar { width: 36px; height: 36px; border-radius: 50%; display: flex; align-items: center; justify-content: center; background: white; font-weight: 700; font-size: 1rem; }
.btn-fechar:hover { background: var(--borda); }
.drawer-itens { flex: 1; overflow-y: auto; padding: 1.25rem; }
.item-carrinho { background: white; border-radius: 12px; padding: 1rem; margin-bottom: .75rem; display: flex; justify-content: space-between; gap: 1rem; }
.item-info { flex: 1; }
.item-info strong { display: block; margin-bottom: .25rem; }
.item-info p { font-size: .85rem; color: var(--texto-secundario); margin-bottom: .5rem; }
.item-total { text-align: right; }
.item-total strong { display: block; margin-bottom: .5rem; color: var(--secundaria); }
.qtd-controle { display: inline-flex; align-items: center; gap: .5rem; background: var(--fundo); border-radius: 999px; padding: .2rem; }
.qtd-controle button { width: 28px; height: 28px; border-radius: 50%; background: white; font-weight: 700; color: var(--primaria); }
.qtd-controle span { min-width: 24px; text-align: center; font-weight: 600; }
.btn-remover { font-size: .8rem; color: #D64545; text-decoration: underline; }
.drawer-footer { padding: 1.25rem; border-top: 1px solid var(--borda); background: white; }
.total-linha { display: flex; justify-content: space-between; align-items: center; margin-bottom: 1rem; font-size: 1.15rem; }
.total-linha strong { color: var(--primaria); font-size: 1.4rem; }

/* Modal login */
.modal-overlay { position: fixed; inset: 0; background: rgba(46,26,22,.6); z-index: 100; display: flex; align-items: center; justify-content: center; padding: 1rem; }
.modal { background: var(--fundo); border-radius: 20px; padding: 2rem; max-width: 420px; width: 100%; position: relative; box-shadow: var(--sombra-forte); }
.modal h2 { font-family: Fraunces, serif; font-size: 1.75rem; margin-bottom: 1.25rem; color: var(--primaria); }
.modal-fechar { position: absolute; top: 1rem; right: 1rem; }
.login-toggle { margin-top: 1rem; text-align: center; font-size: .9rem; }
.login-toggle a { color: var(--primaria); font-weight: 600; }

/* Form */
.form { display: flex; flex-direction: column; gap: 1rem; }
.form label { display: flex; flex-direction: column; gap: .35rem; font-size: .9rem; font-weight: 500; color: var(--texto); }
.form input, .form textarea { padding: .75rem 1rem; border-radius: 10px; border: 1px solid var(--borda); font-family: inherit; font-size: .95rem; background: white; }
.form input:focus, .form textarea:focus { outline: 2px solid var(--primaria); border-color: transparent; }
.form fieldset { border: none; padding: 0; }
.form legend { font-weight: 700; margin-bottom: .75rem; font-size: 1rem; }
.form .row { display: grid; grid-template-columns: 1fr 1fr; gap: .75rem; }
.radio-card { display: flex; align-items: center; gap: .75rem; padding: .85rem 1rem; border-radius: 10px; border: 2px solid var(--borda); background: white; cursor: pointer; margin-bottom: .5rem; transition: border-color .15s, background .15s; flex-direction: row !important; }
.radio-card:hover { border-color: var(--primaria); }
.radio-card input:checked + span { color: var(--primaria); font-weight: 600; }
.radio-card input { accent-color: var(--primaria); }

/* Checkout */
.checkout-main { padding: 2.5rem 0 5rem; }
.checkout-main h1 { font-family: Fraunces, serif; font-size: 2rem; margin-bottom: 2rem; }
.checkout-grid { display: grid; grid-template-columns: 1fr; gap: 2rem; }
@media (min-width: 900px) { .checkout-grid { grid-template-columns: 1.4fr 1fr; } }
.checkout-form-col fieldset { background: white; border-radius: 16px; padding: 1.25rem; margin-bottom: 1rem; border: 1px solid var(--borda); }
.resumo-card { background: white; border-radius: 16px; padding: 1.5rem; box-shadow: var(--sombra); position: sticky; top: 90px; }
.resumo-card h2 { font-family: Fraunces, serif; font-size: 1.3rem; margin-bottom: 1rem; }
.resumo-item { display: flex; justify-content: space-between; padding: .5rem 0; font-size: .9rem; gap: .5rem; }
.resumo-item span { color: var(--texto-secundario); }
.resumo-card hr { border: none; border-top: 1px solid var(--borda); margin: 1rem 0; }
.resumo-linha { display: flex; justify-content: space-between; padding: .4rem 0; font-size: .9rem; }
.resumo-linha.total { font-size: 1.15rem; margin-top: .5rem; padding-top: .75rem; border-top: 1px solid var(--borda); }
.resumo-linha.total strong { color: var(--primaria); font-size: 1.3rem; }
.resumo-card .btn-block { margin-top: 1rem; }

/* Pedido */
.pedido-main { padding: 2.5rem 0 5rem; max-width: 800px; }
.pedido-main h1 { font-family: Fraunces, serif; font-size: 2rem; margin-bottom: 2rem; }
.status-timeline { display: flex; justify-content: space-between; gap: .5rem; background: white; border-radius: 16px; padding: 1.5rem 1rem; margin-bottom: 2rem; box-shadow: var(--sombra); overflow-x: auto; }
.step { display: flex; flex-direction: column; align-items: center; gap: .5rem; flex: 1; min-width: 70px; opacity: .3; transition: opacity .3s; }
.step.concluido { opacity: 1; }
.step.atual .step-icon { background: var(--primaria); color: white; }
.step-icon { width: 40px; height: 40px; border-radius: 50%; background: var(--borda); display: flex; align-items: center; justify-content: center; font-weight: 700; font-size: .95rem; color: var(--texto-secundario); }
.step.concluido .step-icon { background: var(--primaria); color: white; }
.step-label { font-size: .75rem; text-align: center; color: var(--texto-secundario); font-weight: 600; }
.pedido-main .btn-secundario { margin-top: 2rem; }

/* Toast */
.toast { position: fixed; bottom: 2rem; right: 2rem; padding: 1rem 1.5rem; border-radius: 12px; font-weight: 600; color: white; z-index: 200; box-shadow: var(--sombra-forte); animation: slideIn .25s ease; }
.toast.sucesso { background: #2FA36B; }
.toast.erro { background: #D64545; }
@keyframes slideIn { from { transform: translateY(20px); opacity: 0; } to { transform: translateY(0); opacity: 1; } }

@media (max-width: 640px) {
  .hero-section { padding: 2.5rem 0 2rem; }
  .drawer { width: 100vw; }
  .toast { left: 1rem; right: 1rem; bottom: 1rem; }
  .checkout-main, .pedido-main { padding: 1.5rem 0 3rem; }
  .status-timeline { padding: 1rem .5rem; }
  .step-label { font-size: .65rem; }
}
'@

Write-Host ""
Write-Host "Etapa 4 concluida: 12 arquivos criados/atualizados." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) npm run dev   (se nao estiver rodando)" -ForegroundColor Yellow
Write-Host "  2) Abre http://localhost:3000 no navegador" -ForegroundColor Yellow