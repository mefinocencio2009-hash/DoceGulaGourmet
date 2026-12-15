# setup-etapa6b.ps1 - Etapa 6B: cupons + minha conta + pedir novamente + realtime
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- BACKEND ----------

New-File "src/controllers/couponController.js" @'
import db from '../config/db.js';

export function validarCupomDb(codigo, subtotal) {
  if (!codigo) return { ok: false, erro: 'Cupom vazio' };
  const cupom = db.prepare('SELECT * FROM coupons WHERE codigo = ? AND ativo = 1').get(String(codigo).trim().toUpperCase());
  if (!cupom) return { ok: false, erro: 'Cupom invalido' };
  if (cupom.validade && new Date(cupom.validade) < new Date()) return { ok: false, erro: 'Cupom expirado' };
  if (cupom.usos_maximos !== null && cupom.usos_atuais >= cupom.usos_maximos) return { ok: false, erro: 'Cupom esgotado' };
  if (subtotal < cupom.minimo_compra) return { ok: false, erro: 'Minimo de R$ ' + cupom.minimo_compra.toFixed(2) + ' para este cupom' };
  let desconto = cupom.tipo === 'percentual' ? (subtotal * cupom.valor / 100) : cupom.valor;
  desconto = Math.min(desconto, subtotal);
  return { ok: true, cupom, desconto };
}

// Endpoint publico: cliente valida antes de finalizar
export function validar(req, res) {
  const { codigo, subtotal } = req.body || {};
  if (!codigo || subtotal === undefined) return res.status(400).json({ erro: 'codigo e subtotal obrigatorios' });
  const r = validarCupomDb(codigo, Number(subtotal));
  if (!r.ok) return res.status(400).json({ erro: r.erro });
  res.json({ cupom: { id: r.cupom.id, codigo: r.cupom.codigo, tipo: r.cupom.tipo, valor: r.cupom.valor }, desconto: r.desconto });
}

// Admin CRUD
export function listar(req, res) {
  const rows = db.prepare('SELECT * FROM coupons ORDER BY criado_em DESC').all();
  res.json({ cupons: rows.map(c => ({ ...c, criado_em: undefined })) });
}

export function criar(req, res, next) {
  try {
    const { codigo, tipo, valor, minimo_compra, validade, usos_maximos, ativo } = req.body || {};
    if (!codigo || !codigo.trim()) return res.status(400).json({ erro: 'Codigo obrigatorio' });
    if (!['percentual', 'fixo'].includes(tipo)) return res.status(400).json({ erro: 'Tipo invalido' });
    if (!valor || Number(valor) <= 0) return res.status(400).json({ erro: 'Valor deve ser > 0' });

    const codigoNorm = codigo.trim().toUpperCase();
    if (db.prepare('SELECT id FROM coupons WHERE codigo = ?').get(codigoNorm)) {
      return res.status(409).json({ erro: 'Ja existe um cupom com este codigo' });
    }
    const info = db.prepare('INSERT INTO coupons (codigo, tipo, valor, minimo_compra, validade, usos_maximos, ativo) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(codigoNorm, tipo, Number(valor), Number(minimo_compra) || 0, validade || null, usos_maximos ? Number(usos_maximos) : null, ativo !== undefined ? Number(ativo) : 1);
    const cupom = db.prepare('SELECT * FROM coupons WHERE id = ?').get(info.lastInsertRowid);
    res.status(201).json({ cupom });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM coupons WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Cupom nao encontrado' });
    const b = req.body || {};
    const codigo = b.codigo?.trim().toUpperCase() ?? atual.codigo;
    if (codigo !== atual.codigo) {
      if (db.prepare('SELECT id FROM coupons WHERE codigo = ? AND id <> ?').get(codigo, id)) {
        return res.status(409).json({ erro: 'Ja existe um cupom com este codigo' });
      }
    }
    const tipo = b.tipo ?? atual.tipo;
    const valor = b.valor !== undefined ? Number(b.valor) : atual.valor;
    const minimo = b.minimo_compra !== undefined ? Number(b.minimo_compra) : atual.minimo_compra;
    const validade = b.validade !== undefined ? (b.validade || null) : atual.validade;
    const max = b.usos_maximos !== undefined ? (b.usos_maximos ? Number(b.usos_maximos) : null) : atual.usos_maximos;
    const ativo = b.ativo !== undefined ? Number(b.ativo) : atual.ativo;

    db.prepare('UPDATE coupons SET codigo = ?, tipo = ?, valor = ?, minimo_compra = ?, validade = ?, usos_maximos = ?, ativo = ? WHERE id = ?')
      .run(codigo, tipo, valor, minimo, validade, max, ativo, id);
    res.json({ cupom: db.prepare('SELECT * FROM coupons WHERE id = ?').get(id) });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const c = db.prepare('SELECT ativo FROM coupons WHERE id = ?').get(id);
  if (!c) return res.status(404).json({ erro: 'Cupom nao encontrado' });
  const novo = c.ativo ? 0 : 1;
  db.prepare('UPDATE coupons SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function deletar(req, res) {
  const info = db.prepare('DELETE FROM coupons WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Cupom nao encontrado' });
  res.status(204).end();
}
'@

New-File "src/routes/coupons.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { validar, listar, criar, atualizar, toggleAtivo, deletar } from '../controllers/couponController.js';

const router = Router();
router.post('/validar', autenticar, validar);

router.get('/', autenticar, autorizarAdmin, listar);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

# orderController atualizado: aceita cupom_codigo
New-File "src/controllers/orderController.js" @'
import db from '../config/db.js';
import { validarCupomDb } from './couponController.js';

const TAXA_ENTREGA = Number(process.env.TAXA_ENTREGA || 5);
const STATUS_VALIDOS = ['PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO'];
const FORMAS_PGTO = ['pix','dinheiro','cartao_entrega'];
const TIPOS_ENTREGA = ['entrega','retirada'];

const criarPedidoTx = db.transaction((cliente_id, payload) => {
  const { itens, tipo_entrega, forma_pagamento, endereco, observacao, cupom_codigo } = payload;
  if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  if (!FORMAS_PGTO.includes(forma_pagamento)) throw { status: 400, message: 'Forma de pagamento invalida' };
  if (!TIPOS_ENTREGA.includes(tipo_entrega)) throw { status: 400, message: 'Tipo de entrega invalido' };
  if (tipo_entrega === 'entrega') {
    if (!endereco || !endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
      throw { status: 400, message: 'Endereco completo e obrigatorio para entrega' };
    }
  }

  let subtotal = 0;
  const processados = [];
  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) throw { status: 400, message: 'Quantidade invalida' };
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };
    const sub = produto.preco * qtd;
    subtotal += sub;
    processados.push({ produto_id: produto.id, produto_nome: produto.nome, preco_unitario: produto.preco, quantidade: qtd, subtotal: sub, observacao: item.observacao || null });
  }

  let desconto = 0;
  let cupomAplicado = null;
  if (cupom_codigo) {
    const r = validarCupomDb(cupom_codigo, subtotal);
    if (!r.ok) throw { status: 400, message: r.erro };
    desconto = r.desconto;
    cupomAplicado = r.cupom;
  }

  const taxa = tipo_entrega === 'entrega' ? TAXA_ENTREGA : 0;
  const total = Math.max(0, subtotal + taxa - desconto);

  const info = db.prepare(
    'INSERT INTO orders (cliente_id, status, total, taxa_entrega, desconto, forma_pagamento, tipo_entrega, ' +
    'endereco_rua, endereco_numero, endereco_bairro, endereco_cidade, endereco_cep, endereco_complemento, observacao) ' +
    "VALUES (?, 'PENDENTE', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).run(cliente_id, total, taxa, desconto, forma_pagamento, tipo_entrega, endereco?.rua || null, endereco?.numero || null, endereco?.bairro || null, endereco?.cidade || null, endereco?.cep || null, endereco?.complemento || null, observacao || null);

  const pedido_id = info.lastInsertRowid;
  const stmtItem = db.prepare('INSERT INTO order_items (pedido_id, produto_id, produto_nome, preco_unitario, quantidade, subtotal, observacao) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const stmtEstoque = db.prepare('UPDATE products SET estoque = estoque - ? WHERE id = ?');
  for (const it of processados) {
    stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
  if (cupomAplicado) {
    db.prepare('UPDATE coupons SET usos_atuais = usos_atuais + 1 WHERE id = ?').run(cupomAplicado.id);
  }
  return pedido_id;
});

function buscarCompleto(id) {
  const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
  if (!pedido) return null;
  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  const cliente = db.prepare('SELECT nome, email FROM users WHERE id = ?').get(pedido.cliente_id);
  return Object.assign({}, pedido, { itens, cliente });
}

export function criar(req, res, next) {
  try { res.status(201).json({ pedido: buscarCompleto(criarPedidoTx(req.user.id, req.body || {})) }); }
  catch (err) { if (err.status) return res.status(err.status).json({ erro: err.message }); next(err); }
}

export function listarMeus(req, res) {
  const pedidos = db.prepare('SELECT * FROM orders WHERE cliente_id = ? ORDER BY criado_em DESC').all(req.user.id);
  res.json({ pedidos });
}

export function buscarPorId(req, res) {
  const pedido = buscarCompleto(req.params.id);
  if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
  if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
  res.json({ pedido });
}

export function listarTodos(req, res) {
  const { status } = req.query;
  let sql = 'SELECT o.*, u.nome AS cliente_nome FROM orders o LEFT JOIN users u ON u.id = o.cliente_id';
  const params = [];
  if (status) { sql += ' WHERE o.status = ?'; params.push(status); }
  sql += ' ORDER BY o.criado_em DESC LIMIT 200';
  res.json({ pedidos: db.prepare(sql).all(...params) });
}

export function atualizarStatus(req, res, next) {
  try {
    const { id } = req.params;
    const { status } = req.body || {};
    if (!STATUS_VALIDOS.includes(status)) return res.status(400).json({ erro: 'Status invalido' });
    if (!db.prepare('SELECT id FROM orders WHERE id = ?').get(id)) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);
    res.json({ id: Number(id), status });
  } catch (err) { next(err); }
}

export function cancelar(req, res, next) {
  try {
    const { id } = req.params;
    const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
    if (['ENTREGUE','CANCELADO','SAIU_ENTREGA'].includes(pedido.status)) return res.status(400).json({ erro: 'Pedido nao pode ser cancelado neste status' });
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
import adminRoutes from './routes/admin.js';
import addressRoutes from './routes/addresses.js';
import couponRoutes from './routes/coupons.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;
app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'", 'https://cdn.jsdelivr.net'],
      scriptSrcAttr: ["'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  }
}));
app.use(cors({ origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true, credentials: true }));
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);
app.use('/api/categorias', categoryRoutes);
app.use('/api/produtos', productRoutes);
app.use('/api/pedidos', orderRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/enderecos', addressRoutes);
app.use('/api/cupons', couponRoutes);

app.use(express.static(join(__dirname, '..', 'public')));
app.get('/api/health', (req, res) => res.json({ status: 'ok', servico: 'Doce Gula API', versao: '1.0.0' }));
app.get('/admin', (req, res) => res.redirect('/admin/'));
app.get('/', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'index.html')));
app.get('/checkout.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'checkout.html')));
app.get('/pedido.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'pedido.html')));
app.get('/conta.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'conta.html')));

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Admin: http://localhost:${PORT}/admin/`);
});
'@

# ---------- ADMIN: link Cupons na sidebar ----------
New-File "public/js/admin-common.js" @'
function getToken() { return localStorage.getItem('token'); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function logout() {
  const rt = getRefreshToken();
  if (rt) fetch('/api/auth/logout', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: rt }) }).catch(() => {});
  localStorage.removeItem('token'); localStorage.removeItem('refresh_token'); localStorage.removeItem('usuario');
  location.href = '/admin/login.html';
}

let _refreshPromessa = null;
async function _tentarRefresh() {
  if (_refreshPromessa) return _refreshPromessa;
  const rt = getRefreshToken();
  if (!rt) return null;
  _refreshPromessa = (async () => {
    try {
      const res = await fetch('/api/auth/refresh', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: rt }) });
      if (!res.ok) { logout(); return null; }
      const data = await res.json();
      localStorage.setItem('token', data.token);
      if (data.user) localStorage.setItem('usuario', JSON.stringify(data.user));
      return data.token;
    } catch { return null; }
    finally { setTimeout(() => { _refreshPromessa = null; }, 500); }
  })();
  return _refreshPromessa;
}

async function adminFetch(path, options = {}, _tentou = false) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch('/api' + path, Object.assign({}, options, { headers }));
  if (res.status === 401 && !_tentou && getRefreshToken()) {
    const novo = await _tentarRefresh();
    if (novo) return adminFetch(path, options, true);
    logout(); return;
  }
  let data = null;
  const ct = res.headers.get('content-type') || '';
  if (ct.includes('application/json')) data = await res.json();
  if (!res.ok) {
    if (res.status === 401 || res.status === 403) { logout(); return; }
    throw new Error((data && data.erro) || ('Erro ' + res.status));
  }
  return data;
}

function guardAdmin() {
  const user = getUsuario();
  if (!user || user.role !== 'admin') { location.href = '/admin/login.html'; return false; }
  return true;
}

function renderSidebar(ativo) {
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: 'D', key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: 'P', key: 'pedidos' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' }
  ];
  const el = document.getElementById('sidebar');
  if (!el) return;
  const user = getUsuario();
  el.innerHTML =
    '<div class="sidebar-logo">Doce Gula <span>admin</span></div>' +
    '<nav class="sidebar-nav">' +
    links.map(l => '<a href="' + l.href + '" class="' + (l.key === ativo ? 'active' : '') + '"><span class="nav-icone">' + l.icon + '</span> ' + l.label + '</a>').join('') +
    '</nav>' +
    '<div class="sidebar-footer"><div class="sidebar-user">' + (user ? user.nome : 'Admin') + '</div><button class="btn-sair">Sair</button></div>';
  el.querySelector('.btn-sair').addEventListener('click', logout);
}

function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}

function fmtPreco(v) { return 'R$ ' + Number(v).toFixed(2).replace('.', ','); }
function fmtData(s) { return new Date(s).toLocaleString('pt-BR'); }

document.addEventListener('click', (e) => {
  if (e.target.closest('.btn-fechar')) {
    const modal = e.target.closest('.modal-overlay');
    if (modal) modal.classList.add('hidden');
  }
  if (e.target.matches('.btn-sair')) { e.preventDefault(); logout(); }
});

window.logout = logout;
'@

New-File "public/admin/cupons.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Cupons - Doce Gula Admin</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/admin.css">
</head>
<body>
  <div class="admin-layout">
    <aside id="sidebar"></aside>
    <main class="admin-main">
      <div class="admin-header">
        <div><h1>Cupons</h1><p class="subtitulo">Codigos de desconto</p></div>
        <button class="btn-admin btn-admin-primary" onclick="abrirForm()">+ Novo cupom</button>
      </div>
      <div class="tabela-wrap">
        <table>
          <thead><tr><th>Codigo</th><th>Tipo</th><th>Valor</th><th>Minimo</th><th>Validade</th><th>Usos</th><th>Status</th><th>Acoes</th></tr></thead>
          <tbody id="tbody-cupons"><tr><td colspan="8" class="vazio">Carregando...</td></tr></tbody>
        </table>
      </div>
    </main>
  </div>

  <div id="modal-form" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharForm()">X</button>
      <h2 id="form-titulo">Novo cupom</h2>
      <form class="form-admin" id="form-cupom">
        <input type="hidden" id="form-id">
        <label>Codigo <input type="text" id="form-codigo" required placeholder="BEMVINDO10" style="text-transform:uppercase"></label>
        <div class="row">
          <label>Tipo <select id="form-tipo"><option value="percentual">Percentual (%)</option><option value="fixo">Fixo (R$)</option></select></label>
          <label>Valor <input type="number" id="form-valor" step="0.01" min="0.01" required></label>
        </div>
        <div class="row">
          <label>Minimo de compra (R$) <input type="number" id="form-minimo" step="0.01" min="0" value="0"></label>
          <label>Usos maximos <input type="number" id="form-max" min="1" placeholder="ilimitado"></label>
        </div>
        <label>Validade <input type="datetime-local" id="form-validade"></label>
        <button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>
      </form>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>
  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-cupons.js"></script>
</body>
</html>
'@

New-File "public/js/admin-cupons.js" @'
let cupons = [];

async function carregar() {
  try {
    const data = await adminFetch('/cupons');
    cupons = data.cupons;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-cupons');
  if (cupons.length === 0) { tbody.innerHTML = '<tr><td colspan="8" class="vazio">Nenhum cupom. Crie o primeiro!</td></tr>'; return; }
  tbody.innerHTML = cupons.map(c => {
    const valor = c.tipo === 'percentual' ? c.valor + '%' : fmtPreco(c.valor);
    const usos = c.usos_maximos !== null ? c.usos_atuais + '/' + c.usos_maximos : c.usos_atuais + '/∞';
    const validade = c.validade ? new Date(c.validade).toLocaleDateString('pt-BR') : '∞';
    return '<tr>' +
      '<td><strong>' + c.codigo + '</strong></td>' +
      '<td>' + (c.tipo === 'percentual' ? 'Percentual' : 'Fixo') + '</td>' +
      '<td><strong>' + valor + '</strong></td>' +
      '<td>' + fmtPreco(c.minimo_compra) + '</td>' +
      '<td>' + validade + '</td>' +
      '<td>' + usos + '</td>' +
      '<td><span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (c.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
      '<td><div class="acoes">' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="editar(' + c.id + ')">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="toggle(' + c.id + ')">' + (c.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" onclick="deletar(' + c.id + ')">Excluir</button>' +
      '</div></td></tr>';
  }).join('');
}

function abrirForm(c) {
  if (c) {
    document.getElementById('form-titulo').textContent = 'Editar cupom';
    document.getElementById('form-id').value = c.id;
    document.getElementById('form-codigo').value = c.codigo;
    document.getElementById('form-tipo').value = c.tipo;
    document.getElementById('form-valor').value = c.valor;
    document.getElementById('form-minimo').value = c.minimo_compra;
    document.getElementById('form-max').value = c.usos_maximos || '';
    document.getElementById('form-validade').value = c.validade ? new Date(c.validade).toISOString().slice(0, 16) : '';
  } else {
    document.getElementById('form-titulo').textContent = 'Novo cupom';
    document.getElementById('form-cupom').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-minimo').value = 0;
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }
function editar(id) { const c = cupons.find(x => x.id === id); if (c) abrirForm(c); }
async function toggle(id) { try { await adminFetch('/cupons/' + id + '/ativo', { method: 'PATCH' }); toast('Alterado'); await carregar(); } catch (e) { toast(e.message, 'erro'); } }
async function deletar(id) {
  if (!confirm('Excluir este cupom?')) return;
  try { await adminFetch('/cupons/' + id, { method: 'DELETE' }); toast('Excluido'); await carregar(); } catch (e) { toast(e.message, 'erro'); }
}

window.abrirForm = abrirForm;
window.fecharForm = fecharForm;
window.editar = editar;
window.toggle = toggle;
window.deletar = deletar;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('cupons');
  document.getElementById('form-cupom').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      codigo: document.getElementById('form-codigo').value.trim(),
      tipo: document.getElementById('form-tipo').value,
      valor: Number(document.getElementById('form-valor').value),
      minimo_compra: Number(document.getElementById('form-minimo').value) || 0,
      usos_maximos: document.getElementById('form-max').value ? Number(document.getElementById('form-max').value) : null,
      validade: document.getElementById('form-validade').value || null
    };
    try {
      if (id) { await adminFetch('/cupons/' + id, { method: 'PUT', body }); toast('Cupom atualizado'); }
      else { await adminFetch('/cupons', { method: 'POST', body }); toast('Cupom criado'); }
      fecharForm(); await carregar();
    } catch (err) { toast(err.message, 'erro'); }
  });
  carregar();
});
'@

# ---------- CLIENTE: minha conta ----------
New-File "public/conta.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Minha conta - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/conta.css">
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <nav class="header-nav">
        <a href="/" class="btn btn-ghost">Cardapio</a>
        <button id="btn-carrinho" class="btn btn-carrinho">Carrinho <span id="carrinho-contador" class="contador hidden">0</span></button>
      </nav>
    </div>
  </header>

  <main class="container conta-main">
    <h1>Minha conta</h1>
    <div class="tabs">
      <button class="tab active" data-tab="pedidos">Pedidos</button>
      <button class="tab" data-tab="enderecos">Enderecos</button>
      <button class="tab" data-tab="perfil">Perfil</button>
    </div>

    <section id="tab-pedidos" class="tab-content active">
      <div id="lista-pedidos"><p class="loading">Carregando...</p></div>
    </section>

    <section id="tab-enderecos" class="tab-content">
      <button class="btn btn-primario" id="btn-novo-endereco">+ Novo endereco</button>
      <div id="lista-enderecos"></div>
    </section>

    <section id="tab-perfil" class="tab-content">
      <div id="perfil-info"></div>
    </section>
  </main>

  <div id="modal-endereco" class="modal-overlay hidden">
    <div class="modal">
      <button class="btn-fechar modal-fechar" onclick="fecharEndereco()">X</button>
      <h2 id="end-titulo">Novo endereco</h2>
      <form id="form-endereco" class="form">
        <input type="hidden" id="end-id">
        <label>Rua <input type="text" id="end-rua" required></label>
        <div class="row">
          <label>Numero <input type="text" id="end-numero" required></label>
          <label>Complemento <input type="text" id="end-complemento"></label>
        </div>
        <label>Bairro <input type="text" id="end-bairro" required></label>
        <div class="row">
          <label>Cidade <input type="text" id="end-cidade" required></label>
          <label>CEP <input type="text" id="end-cep" required></label>
        </div>
        <label style="flex-direction:row;align-items:center;gap:.5rem;font-weight:500">
          <input type="checkbox" id="end-padrao" style="width:auto"> Usar como padrao
        </label>
        <button type="submit" class="btn btn-primario btn-block">Salvar</button>
      </form>
    </div>
  </div>

  <div id="carrinho-drawer" class="drawer hidden">
    <header class="drawer-header"><h2>Seu carrinho</h2><button id="fechar-carrinho" class="btn-fechar">X</button></header>
    <div id="carrinho-itens" class="drawer-itens"></div>
    <footer class="drawer-footer">
      <div class="total-linha"><span>Total</span><strong id="carrinho-total">R$ 0,00</strong></div>
      <button id="btn-finalizar" class="btn btn-primario btn-block" onclick="location.href='/checkout.html'">Finalizar pedido</button>
    </footer>
  </div>
  <div id="carrinho-overlay" class="drawer-overlay hidden"></div>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/conta.js"></script>
</body>
</html>
'@

New-File "public/css/conta.css" @'
.conta-main { padding: 2.5rem 0 5rem; max-width: 1000px; }
.conta-main h1 { font-family: Fraunces, serif; font-size: 2rem; margin-bottom: 1.5rem; }
.tabs { display: flex; gap: .25rem; border-bottom: 2px solid var(--borda); margin-bottom: 2rem; }
.tab { padding: .85rem 1.25rem; background: transparent; border: none; border-bottom: 2px solid transparent; margin-bottom: -2px; font-weight: 600; color: var(--texto-secundario); cursor: pointer; transition: color .15s, border-color .15s; }
.tab:hover { color: var(--primaria); }
.tab.active { color: var(--primaria); border-bottom-color: var(--primaria); }
.tab-content { display: none; }
.tab-content.active { display: block; }

.pedido-card { background: white; border-radius: 14px; padding: 1.25rem; margin-bottom: 1rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); }
.pedido-card-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: .75rem; gap: .5rem; flex-wrap: wrap; }
.pedido-card-id { font-family: Fraunces, serif; font-weight: 900; color: var(--primaria); font-size: 1.1rem; }
.pedido-card-data { font-size: .85rem; color: var(--texto-secundario); }
.pedido-status { display: inline-block; padding: .25rem .75rem; border-radius: 999px; font-size: .75rem; font-weight: 700; text-transform: uppercase; letter-spacing: .04em; }
.status-PENDENTE { background: #FFF2D9; color: #B37B00; }
.status-CONFIRMADO { background: #E0F0FF; color: #1F5C99; }
.status-EM_PREPARO { background: #FFE4C4; color: #A65A00; }
.status-PRONTO { background: #E5F5E5; color: #2E7D32; }
.status-SAIU_ENTREGA { background: #E8DEFF; color: #5E35B1; }
.status-ENTREGUE { background: #D9F2E4; color: var(--sucesso); }
.status-CANCELADO { background: #F5E5E5; color: var(--erro); }
.pedido-itens { font-size: .9rem; color: var(--texto-secundario); margin: .5rem 0; }
.pedido-footer { display: flex; justify-content: space-between; align-items: center; margin-top: .75rem; flex-wrap: wrap; gap: .5rem; }
.pedido-total { font-family: Fraunces, serif; font-size: 1.2rem; font-weight: 900; color: var(--primaria); }
.pedido-acoes { display: flex; gap: .5rem; }

.endereco-card { background: white; border-radius: 14px; padding: 1.25rem; margin-top: 1rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); display: flex; justify-content: space-between; align-items: flex-start; gap: 1rem; flex-wrap: wrap; }
.endereco-card .info { flex: 1; }
.endereco-card .info strong { display: block; margin-bottom: .3rem; }
.endereco-card .info p { font-size: .9rem; color: var(--texto-secundario); }
.endereco-card .badge-padrao { display: inline-block; background: var(--primaria); color: white; padding: .15rem .55rem; border-radius: 999px; font-size: .7rem; font-weight: 700; margin-left: .5rem; vertical-align: middle; }
.endereco-card .acoes { display: flex; gap: .35rem; flex-wrap: wrap; }
.btn-mini { padding: .4rem .75rem; border-radius: 8px; font-size: .8rem; font-weight: 600; cursor: pointer; border: 1px solid var(--borda); background: white; }
.btn-mini:hover { background: var(--fundo); }
.btn-mini-danger { color: var(--erro); border-color: rgba(214,69,69,.3); }
.btn-mini-danger:hover { background: #F5E5E5; }

#perfil-info { background: white; border-radius: 14px; padding: 1.5rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); max-width: 500px; }
#perfil-info label { display: block; margin-bottom: 1rem; font-size: .85rem; font-weight: 600; }
#perfil-info label span { display: block; font-weight: 400; color: var(--texto-secundario); margin-top: .25rem; padding: .5rem .75rem; background: var(--fundo); border-radius: 8px; }

.pedido-vazio { text-align: center; padding: 3rem 1rem; color: var(--texto-secundario); }
'@

New-File "public/js/conta.js" @'
document.addEventListener('DOMContentLoaded', () => {
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  configurarTabs();
  carregarPedidos();
  carregarEnderecos();
  carregarPerfil();
  configurarCarrinho();
  configurarEndereco();
});

function configurarTabs() {
  document.querySelectorAll('.tab').forEach(t => {
    t.addEventListener('click', () => {
      document.querySelectorAll('.tab').forEach(x => x.classList.remove('active'));
      document.querySelectorAll('.tab-content').forEach(x => x.classList.remove('active'));
      t.classList.add('active');
      document.getElementById('tab-' + t.dataset.tab).classList.add('active');
    });
  });
}

function configurarCarrinho() {
  const drawer = document.getElementById('carrinho-drawer');
  const overlay = document.getElementById('carrinho-overlay');
  const abrir = () => { drawer.classList.remove('hidden'); overlay.classList.remove('hidden'); carrinho.atualizarUI(); };
  const fechar = () => { drawer.classList.add('hidden'); overlay.classList.add('hidden'); };
  document.getElementById('btn-carrinho').onclick = abrir;
  document.getElementById('fechar-carrinho').onclick = fechar;
  overlay.onclick = fechar;
  carrinho.atualizarUI();
}

const STATUS_LABEL = {
  PENDENTE: 'Recebido', CONFIRMADO: 'Confirmado', EM_PREPARO: 'Em preparo',
  PRONTO: 'Pronto', SAIU_ENTREGA: 'Saiu p/ entrega', ENTREGUE: 'Entregue', CANCELADO: 'Cancelado'
};

async function carregarPedidos() {
  try {
    const data = await apiFetch('/pedidos/meus');
    const lista = document.getElementById('lista-pedidos');
    if (data.pedidos.length === 0) {
      lista.innerHTML = '<p class="pedido-vazio">Voce ainda nao fez pedidos. <a href="/" style="color:var(--primaria);font-weight:600">Ver cardapio</a></p>';
      return;
    }
    lista.innerHTML = data.pedidos.map(p =>
      '<div class="pedido-card">' +
      '<div class="pedido-card-header">' +
      '<span class="pedido-card-id">Pedido #' + p.id + '</span>' +
      '<span class="pedido-status status-' + p.status + '">' + (STATUS_LABEL[p.status] || p.status) + '</span>' +
      '</div>' +
      '<p class="pedido-card-data">' + new Date(p.criado_em).toLocaleString('pt-BR') + '</p>' +
      '<div class="pedido-footer">' +
      '<strong class="pedido-total">R$ ' + p.total.toFixed(2).replace('.', ',') + '</strong>' +
      '<div class="pedido-acoes">' +
      '<a href="/pedido.html?id=' + p.id + '" class="btn-mini">Acompanhar</a>' +
      (p.status !== 'CANCELADO' ? '<button class="btn-mini" onclick="pedirNovamente(' + p.id + ')">Pedir novamente</button>' : '') +
      '</div></div></div>'
    ).join('');
  } catch (e) { document.getElementById('lista-pedidos').innerHTML = '<p class="pedido-vazio">Erro: ' + e.message + '</p>'; }
}

async function pedirNovamente(id) {
  try {
    const data = await apiFetch('/pedidos/' + id);
    const pedido = data.pedido;
    carrinho.limpar();
    const itens = [];
    for (const it of pedido.itens) {
      if (!it.produto_id) continue;
      try {
        const prod = await apiFetch('/produtos/' + it.produto_id);
        if (prod.produto.estoque >= it.quantidade) {
          carrinho.adicionar(prod.produto, it.quantidade);
        } else {
          toast('Estoque insuficiente para ' + it.produto_nome, 'erro');
        }
      } catch { toast('Produto ' + it.produto_nome + ' nao esta mais disponivel', 'erro'); }
    }
    toast('Carrinho recriado! Revise e finalize.');
    setTimeout(() => { location.href = '/checkout.html'; }, 800);
  } catch (e) { toast(e.message, 'erro'); }
}
window.pedirNovamente = pedirNovamente;

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    const lista = document.getElementById('lista-enderecos');
    if (data.enderecos.length === 0) {
      lista.innerHTML = '<p class="pedido-vazio">Nenhum endereco salvo.</p>';
      return;
    }
    lista.innerHTML = data.enderecos.map(e =>
      '<div class="endereco-card">' +
      '<div class="info"><strong>' + e.rua + ', ' + e.numero + (e.padrao ? '<span class="badge-padrao">Padrao</span>' : '') + '</strong>' +
      '<p>' + (e.complemento || '') + (e.complemento ? ' - ' : '') + e.bairro + ', ' + e.cidade + ' - CEP ' + e.cep + '</p></div>' +
      '<div class="acoes">' +
      (e.padrao ? '' : '<button class="btn-mini" onclick="definirPadrao(' + e.id + ')">Tornar padrao</button>') +
      '<button class="btn-mini" onclick="editarEndereco(' + e.id + ')">Editar</button>' +
      '<button class="btn-mini btn-mini-danger" onclick="deletarEndereco(' + e.id + ')">Excluir</button>' +
      '</div></div>'
    ).join('');
  } catch (e) { toast(e.message, 'erro'); }
}

let enderecosCache = [];

function configurarEndereco() {
  document.getElementById('btn-novo-endereco').onclick = () => abrirEndereco();
  document.getElementById('form-endereco').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('end-id').value;
    const body = {
      rua: document.getElementById('end-rua').value.trim(),
      numero: document.getElementById('end-numero').value.trim(),
      complemento: document.getElementById('end-complemento').value.trim(),
      bairro: document.getElementById('end-bairro').value.trim(),
      cidade: document.getElementById('end-cidade').value.trim(),
      cep: document.getElementById('end-cep').value.trim(),
      padrao: document.getElementById('end-padrao').checked
    };
    try {
      if (id) await apiFetch('/enderecos/' + id, { method: 'PUT', body });
      else await apiFetch('/enderecos', { method: 'POST', body });
      toast('Endereco salvo');
      fecharEndereco();
      await carregarEnderecos();
    } catch (err) { toast(err.message, 'erro'); }
  });
}

async function abrirEndereco(id) {
  const end = id ? enderecosCache.find(x => x.id === id) : null;
  if (!end) {
    // busca fresca caso não esteja em cache
    try {
      const data = await apiFetch('/enderecos');
      enderecosCache = data.enderecos;
    } catch {}
  }
  const e = id ? enderecosCache.find(x => x.id === id) : null;
  document.getElementById('end-titulo').textContent = e ? 'Editar endereco' : 'Novo endereco';
  document.getElementById('end-id').value = e?.id || '';
  document.getElementById('end-rua').value = e?.rua || '';
  document.getElementById('end-numero').value = e?.numero || '';
  document.getElementById('end-complemento').value = e?.complemento || '';
  document.getElementById('end-bairro').value = e?.bairro || '';
  document.getElementById('end-cidade').value = e?.cidade || '';
  document.getElementById('end-cep').value = e?.cep || '';
  document.getElementById('end-padrao').checked = !!e?.padrao;
  document.getElementById('modal-endereco').classList.remove('hidden');
}

function fecharEndereco() { document.getElementById('modal-endereco').classList.add('hidden'); }
window.fecharEndereco = fecharEndereco;

async function editarEndereco(id) { await abrirEndereco(id); }
window.editarEndereco = editarEndereco;

async function definirPadrao(id) {
  try { await apiFetch('/enderecos/' + id + '/padrao', { method: 'PATCH' }); toast('Endereco padrao atualizado'); await carregarEnderecos(); }
  catch (e) { toast(e.message, 'erro'); }
}
window.definirPadrao = definirPadrao;

async function deletarEndereco(id) {
  if (!confirm('Excluir este endereco?')) return;
  try { await apiFetch('/enderecos/' + id, { method: 'DELETE' }); toast('Excluido'); await carregarEnderecos(); }
  catch (e) { toast(e.message, 'erro'); }
}
window.deletarEndereco = deletarEndereco;

function carregarPerfil() {
  const u = getUsuario();
  if (!u) return;
  document.getElementById('perfil-info').innerHTML =
    '<label>Nome <span>' + u.nome + '</span></label>' +
    '<label>Email <span>' + u.email + '</span></label>' +
    '<label>Telefone <span>' + (u.telefone || 'nao informado') + '</span></label>' +
    '<label>Tipo de conta <span>' + (u.role === 'admin' ? 'Administrador' : 'Cliente') + '</span></label>' +
    '<button class="btn btn-secundario" onclick="if(confirm(\'Sair da conta?\')){logout();location.href=\'/\'}">Sair da conta</button>';
}
'@

# ---------- checkout atualizado com cupom + endereco salvo ----------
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
            <div id="enderecos-salvos" class="enderecos-salvos"></div>
            <div id="endereco-form">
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
            </div>
          </fieldset>

          <fieldset>
            <legend>Forma de pagamento</legend>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="pix" checked><span>Pix</span></label>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="dinheiro"><span>Dinheiro na entrega</span></label>
            <label class="radio-card"><input type="radio" name="forma_pagamento" value="cartao_entrega"><span>Cartao na entrega</span></label>
          </fieldset>

          <fieldset>
            <legend>Cupom de desconto</legend>
            <div class="cupom-row">
              <input type="text" id="cupom-input" placeholder="Digite o codigo" style="text-transform:uppercase">
              <button type="button" id="btn-aplicar-cupom" class="btn btn-primario btn-sm">Aplicar</button>
            </div>
            <div id="cupom-msg" class="cupom-msg hidden"></div>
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
          <div class="resumo-linha hidden" id="linha-desconto"><span>Desconto</span><span id="resumo-desconto" style="color:var(--sucesso)">-R$ 0,00</span></div>
          <div class="resumo-linha total"><span>Total</span><strong id="resumo-total">R$ 0,00</strong></div>
          <button id="btn-confirmar" class="btn btn-primario btn-block">Confirmar pedido</button>
        </div>
      </aside>
    </div>
  </main>

  <div id="toast" class="toast hidden"></div>

  <style>
    .cupom-row { display: flex; gap: .5rem; }
    .cupom-row input { flex: 1; padding: .65rem .85rem; border-radius: 10px; border: 1px solid var(--borda); font-family: inherit; font-size: .9rem; text-transform: uppercase; }
    .cupom-msg { margin-top: .5rem; padding: .5rem .75rem; border-radius: 8px; font-size: .85rem; font-weight: 600; }
    .cupom-msg.ok { background: #D9F2E4; color: var(--sucesso); }
    .cupom-msg.erro { background: #F5E5E5; color: var(--erro); }
    .enderecos-salvos { display: flex; flex-direction: column; gap: .5rem; margin-bottom: 1rem; }
    .enderecos-salvos:empty { display: none; }
    .enderecos-salvos .end-card { padding: .75rem 1rem; border: 2px solid var(--borda); border-radius: 10px; cursor: pointer; background: white; }
    .enderecos-salvos .end-card:hover { border-color: var(--primaria); }
    .enderecos-salvos .end-card.selected { border-color: var(--primaria); background: rgba(201,24,74,.04); }
    .enderecos-salvos .end-card strong { display: block; font-size: .9rem; margin-bottom: .15rem; }
    .enderecos-salvos .end-card p { font-size: .82rem; color: var(--texto-secundario); }
    .end-card-novo { text-align: center; padding: .6rem; border: 2px dashed var(--borda); border-radius: 10px; color: var(--texto-secundario); background: transparent; cursor: pointer; }
    .end-card-novo:hover { border-color: var(--primaria); color: var(--primaria); }
  </style>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/checkout.js"></script>
</body>
</html>
'@

New-File "public/js/checkout.js" @'
const TAXA_ENTREGA = 5.00;
let cupomAplicado = null;
let enderecosSalvos = [];

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    enderecosSalvos = data.enderecos;
    renderEnderecos();
  } catch {}
}

function renderEnderecos() {
  const cont = document.getElementById('enderecos-salvos');
  if (!cont) return;
  if (enderecosSalvos.length === 0) { cont.innerHTML = ''; return; }
  cont.innerHTML = enderecosSalvos.map(e =>
    '<div class="end-card" data-id="' + e.id + '" onclick="selecionarEndereco(' + e.id + ')">' +
    '<strong>' + e.rua + ', ' + e.numero + (e.padrao ? ' (padrao)' : '') + '</strong>' +
    '<p>' + (e.complemento ? e.complemento + ' - ' : '') + e.bairro + ', ' + e.cidade + ' - ' + e.cep + '</p>' +
    '</div>'
  ).join('') + '<button type="button" class="end-card-novo" onclick="selecionarEndereco(null)">+ Usar novo endereco</button>';
}

function selecionarEndereco(id) {
  document.querySelectorAll('.end-card').forEach(c => c.classList.remove('selected'));
  const form = document.getElementById('endereco-form');
  if (id) {
    const e = enderecosSalvos.find(x => x.id === id);
    if (!e) return;
    document.querySelector('.end-card[data-id="' + id + '"]').classList.add('selected');
    document.getElementById('rua').value = e.rua;
    document.getElementById('numero').value = e.numero;
    document.getElementById('complemento').value = e.complemento || '';
    document.getElementById('bairro').value = e.bairro;
    document.getElementById('cidade').value = e.cidade;
    document.getElementById('cep').value = e.cep;
    form.style.display = 'none';
  } else {
    form.style.display = '';
    ['rua','numero','complemento','bairro','cidade','cep'].forEach(id => document.getElementById(id).value = '');
  }
}
window.selecionarEndereco = selecionarEndereco;

function renderizarResumo() {
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }
  document.getElementById('resumo-itens').innerHTML = itens.map(i =>
    '<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.nome + '</span><strong>R$ ' + (i.preco * i.quantidade).toFixed(2).replace('.', ',') + '</strong></div>'
  ).join('');
  const subtotal = carrinho.total();
  const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
  const taxa = tipo === 'entrega' ? TAXA_ENTREGA : 0;
  const desconto = cupomAplicado ? cupomAplicado.desconto : 0;
  const total = Math.max(0, subtotal + taxa - desconto);
  document.getElementById('resumo-subtotal').textContent = 'R$ ' + subtotal.toFixed(2).replace('.', ',');
  document.getElementById('resumo-taxa').textContent = 'R$ ' + taxa.toFixed(2).replace('.', ',');
  if (desconto > 0) {
    document.getElementById('linha-desconto').classList.remove('hidden');
    document.getElementById('resumo-desconto').textContent = '-R$ ' + desconto.toFixed(2).replace('.', ',');
  } else {
    document.getElementById('linha-desconto').classList.add('hidden');
  }
  document.getElementById('resumo-total').textContent = 'R$ ' + total.toFixed(2).replace('.', ',');
}

async function aplicarCupom() {
  const codigo = document.getElementById('cupom-input').value.trim();
  const msg = document.getElementById('cupom-msg');
  if (!codigo) { msg.className = 'cupom-msg erro'; msg.textContent = 'Digite um codigo'; return; }
  try {
    const subtotal = carrinho.total();
    const data = await apiFetch('/cupons/validar', { method: 'POST', body: { codigo, subtotal } });
    cupomAplicado = { codigo: data.cupom.codigo, desconto: data.desconto };
    msg.className = 'cupom-msg ok';
    msg.textContent = 'Cupom aplicado! Desconto: R$ ' + data.desconto.toFixed(2).replace('.', ',');
    renderizarResumo();
  } catch (e) {
    cupomAplicado = null;
    msg.className = 'cupom-msg erro';
    msg.textContent = e.message;
    renderizarResumo();
  }
}

document.addEventListener('DOMContentLoaded', () => {
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  renderizarResumo();
  carregarEnderecos();

  document.querySelectorAll('input[name="tipo_entrega"]').forEach(input => {
    input.addEventListener('change', () => {
      const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
      document.getElementById('fieldset-endereco').style.display = tipo === 'entrega' ? '' : 'none';
      renderizarResumo();
    });
  });

  document.getElementById('btn-aplicar-cupom').onclick = aplicarCupom;

  document.getElementById('btn-confirmar').addEventListener('click', async () => {
    const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
    const forma = document.querySelector('input[name="forma_pagamento"]:checked').value;
    const itens = carrinho.itens().map(i => ({ produto_id: i.produto_id, quantidade: i.quantidade, observacao: i.observacao || '' }));
    const body = { itens, tipo_entrega: tipo, forma_pagamento: forma, observacao: document.getElementById('observacao').value.trim() || null };
    if (cupomAplicado) body.cupom_codigo = cupomAplicado.codigo;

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

# ---------- pedido.js com polling 15s ----------
New-File "public/js/pedido.js" @'
const STEPS = [
  { key: 'PENDENTE', label: 'Recebido', icon: '1' },
  { key: 'CONFIRMADO', label: 'Confirmado', icon: '2' },
  { key: 'EM_PREPARO', label: 'Em preparo', icon: '3' },
  { key: 'PRONTO', label: 'Pronto', icon: '4' },
  { key: 'SAIU_ENTREGA', label: 'Saiu p/ entrega', icon: '5' },
  { key: 'ENTREGUE', label: 'Entregue', icon: '6' }
];
let statusAnterior = null;
let intervalId = null;

async function carregarPedido() {
  const id = new URLSearchParams(location.search).get('id');
  if (!id) { location.href = '/'; return; }
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  try {
    const data = await apiFetch('/pedidos/' + id);
    const p = data.pedido;

    if (statusAnterior !== null && statusAnterior !== p.status) {
      toast('Status atualizado: ' + p.status, 'sucesso');
      if (p.status === 'ENTREGUE') {
        if (intervalId) { clearInterval(intervalId); intervalId = null; }
        document.getElementById('live-badge').textContent = 'Finalizado';
        document.getElementById('live-badge').className = 'live-badge done';
      }
    }
    statusAnterior = p.status;

    document.getElementById('pedido-titulo').textContent = 'Pedido #' + p.id;
    const idx = STEPS.findIndex(s => s.key === p.status);
    const cancelado = p.status === 'CANCELADO';
    document.getElementById('pedido-status').innerHTML = STEPS.map((s, i) =>
      '<div class="step ' + (i <= idx ? 'concluido' : '') + ' ' + (i === idx ? 'atual' : '') + '"><div class="step-icon">' + s.icon + '</div><div class="step-label">' + s.label + '</div></div>'
    ).join('');

    const itens = p.itens.map(i =>
      '<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>R$ ' + i.subtotal.toFixed(2).replace('.', ',') + '</strong></div>'
    ).join('');
    const descontoHtml = p.desconto > 0 ? '<div class="resumo-linha" style="color:#2FA36B"><span>Desconto</span><span>-R$ ' + p.desconto.toFixed(2).replace('.', ',') + '</span></div>' : '';
    document.getElementById('pedido-resumo').innerHTML =
      '<h2>Resumo</h2>' + itens +
      '<hr><div class="resumo-linha"><span>Taxa de entrega</span><span>R$ ' + p.taxa_entrega.toFixed(2).replace('.', ',') + '</span></div>' +
      descontoHtml +
      '<div class="resumo-linha total"><span>Total</span><strong>R$ ' + p.total.toFixed(2).replace('.', ',') + '</strong></div>' +
      (cancelado ? '<p style="text-align:center;color:#D64545;font-weight:700;margin-top:1rem">Pedido cancelado</p>' : '');
  } catch (e) { toast(e.message, 'erro'); }
}

document.addEventListener('DOMContentLoaded', () => {
  carregarPedido();
  // Polling 15s; para quando entregue/cancelado
  intervalId = setInterval(() => {
    if (statusAnterior === 'ENTREGUE' || statusAnterior === 'CANCELADO') {
      clearInterval(intervalId); intervalId = null; return;
    }
    carregarPedido();
  }, 15000);
});
'@

# ---------- Index atualizado: link "Minha conta" no header ----------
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
        <a href="/conta.html" id="link-conta" class="btn btn-ghost hidden">Minha conta</a>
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
      <div class="filtros"><input type="text" id="busca" placeholder="Buscar produto..." class="input-busca"></div>
      <div id="categorias" class="categorias-pills"></div>
      <div id="produtos" class="produtos-grid"><p class="loading">Carregando produtos...</p></div>
    </div>
  </section>

  <div id="carrinho-overlay" class="drawer-overlay hidden"></div>
  <aside id="carrinho-drawer" class="drawer hidden">
    <header class="drawer-header"><h2>Seu carrinho</h2><button id="fechar-carrinho" class="btn-fechar">X</button></header>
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

# ---------- app.js atualizado: link "Minha conta" ----------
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
        <div class="produto-img" ${p.imagem_url ? 'style="background-image:url(\'' + p.imagem_url + '\')"' : ''}>${p.imagem_url ? '' : '<span class="produto-img-placeholder">DG</span>'}</div>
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
  const linkConta = document.getElementById('link-conta');
  if (usuario) {
    nomeEl.textContent = 'Ola, ' + usuario.nome.split(' ')[0] + '!';
    if (linkConta) linkConta.classList.remove('hidden');
    btnLogin.textContent = 'Sair';
    btnLogin.onclick = () => { logout(); location.reload(); };
  } else {
    nomeEl.textContent = '';
    if (linkConta) linkConta.classList.add('hidden');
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
      setToken(data.token); if (data.refresh_token) setRefreshToken(data.refresh_token); setUsuario(data.user);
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
      setToken(data.token); if (data.refresh_token) setRefreshToken(data.refresh_token); setUsuario(data.user);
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
    busca.addEventListener('input', () => { clearTimeout(t); t = setTimeout(() => { buscaAtual = busca.value.trim(); carregarProdutos(); }, 300); });
  }
  if (new URLSearchParams(location.search).get('login') === '1') {
    document.getElementById('login-modal').classList.remove('hidden');
  }
});
'@

# ---------- pedido.html com badge "ao vivo" ----------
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
  <style>
    .live-badge { display: inline-block; padding: .3rem .75rem; border-radius: 999px; font-size: .75rem; font-weight: 700; background: #D9F2E4; color: #2FA36B; margin-bottom: 1rem; }
    .live-badge::before { content: "● "; animation: pulse 1.5s infinite; }
    .live-badge.done { background: #E5E5EA; color: #6E6E73; }
    .live-badge.done::before { content: ""; animation: none; }
    @keyframes pulse { 0%,100% { opacity: 1; } 50% { opacity: .4; } }
  </style>
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <a href="/conta.html" class="btn btn-ghost">Minha conta</a>
    </div>
  </header>
  <main class="container pedido-main">
    <div id="live-badge" class="live-badge">Ao vivo</div>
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

# ---------- TESTES ----------
New-File "tests/api-6b.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Cupons (admin)', () => {
  let token = null;
  const codigo = 'TESTE' + Date.now();

  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('admin cria cupom percentual', async ({ request }) => {
    const r = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo, tipo: 'percentual', valor: 10, minimo_compra: 0 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.cupom.codigo).toBe(codigo.toUpperCase());
    expect(data.cupom.tipo).toBe('percentual');
  });

  test('admin lista cupons', async ({ request }) => {
    const r = await request.get('/api/cupons', { headers: { Authorization: 'Bearer ' + token } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.cupons)).toBeTruthy();
    expect(data.cupons.some(c => c.codigo === codigo.toUpperCase())).toBeTruthy();
  });

  test('cupom duplicado retorna 409', async ({ request }) => {
    const r = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo, tipo: 'percentual', valor: 5 }
    });
    expect(r.status()).toBe(409);
  });

  test('cupom sem token admin retorna 401/403', async ({ request }) => {
    const r = await request.get('/api/cupons');
    expect([401, 403]).toContain(r.status());
  });
});

test.describe('Cupons (cliente valida e aplica)', () => {
  let clienteToken = null;
  const codigo = 'CLI' + Date.now();

  test.beforeAll(async ({ request, baseURL }) => {
    const adminT = await adminToken(request);
    await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { codigo, tipo: 'fixo', valor: 5, minimo_compra: 10 }
    });
    const email = 'cup-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Cupom', email, senha: 'senha123' } });
    if (reg.ok()) clienteToken = (await reg.json()).token;
  });

  test('validar cupom valido', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo, subtotal: 20 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.desconto).toBe(5);
  });

  test('validar cupom com subtotal abaixo do minimo retorna 400', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo, subtotal: 5 }
    });
    expect(r.status()).toBe(400);
  });

  test('validar cupom inexistente retorna 400', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo: 'NAOEXISTE9999', subtotal: 20 }
    });
    expect(r.status()).toBe(400);
  });
});
'@

Write-Host ""
Write-Host "Etapa 6B concluida: 20 arquivos." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test" -ForegroundColor Yellow