# setup-etapa7b.ps1 - Etapa 7B: Modo cozinha + Fidelidade
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- Schema: tabela loyalty_rewards ----------
New-File "database/schema.sql" @'
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  telefone TEXT,
  senha_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'cliente' CHECK(role IN ('cliente', 'admin')),
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS addresses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  rua TEXT NOT NULL,
  numero TEXT NOT NULL,
  bairro TEXT NOT NULL,
  cidade TEXT NOT NULL,
  cep TEXT NOT NULL,
  complemento TEXT,
  padrao INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL UNIQUE,
  ordem INTEGER NOT NULL DEFAULT 0,
  ativo INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL,
  descricao TEXT,
  preco REAL NOT NULL CHECK(preco >= 0),
  categoria_id INTEGER,
  imagem_url TEXT,
  estoque INTEGER NOT NULL DEFAULT 0 CHECK(estoque >= 0),
  ativo INTEGER NOT NULL DEFAULT 1,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (categoria_id) REFERENCES categories(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  cliente_id INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'PENDENTE'
    CHECK(status IN ('PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO')),
  total REAL NOT NULL DEFAULT 0,
  taxa_entrega REAL NOT NULL DEFAULT 0,
  desconto REAL NOT NULL DEFAULT 0,
  forma_pagamento TEXT NOT NULL CHECK(forma_pagamento IN ('pix','dinheiro','cartao_entrega')),
  tipo_entrega TEXT NOT NULL DEFAULT 'entrega' CHECK(tipo_entrega IN ('entrega','retirada')),
  endereco_rua TEXT,
  endereco_numero TEXT,
  endereco_bairro TEXT,
  endereco_cidade TEXT,
  endereco_cep TEXT,
  endereco_complemento TEXT,
  observacao TEXT,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (cliente_id) REFERENCES users(id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pedido_id INTEGER NOT NULL,
  produto_id INTEGER,
  produto_nome TEXT NOT NULL,
  preco_unitario REAL NOT NULL,
  quantidade INTEGER NOT NULL CHECK(quantidade > 0),
  subtotal REAL NOT NULL,
  observacao TEXT,
  FOREIGN KEY (pedido_id) REFERENCES orders(id) ON DELETE CASCADE,
  FOREIGN KEY (produto_id) REFERENCES products(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS coupons (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  codigo TEXT NOT NULL UNIQUE,
  tipo TEXT NOT NULL CHECK(tipo IN ('percentual','fixo')),
  valor REAL NOT NULL CHECK(valor > 0),
  minimo_compra REAL NOT NULL DEFAULT 0,
  validade DATETIME,
  usos_maximos INTEGER,
  usos_atuais INTEGER NOT NULL DEFAULT 0,
  ativo INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  expira_em DATETIME NOT NULL,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS loyalty_rewards (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  marco INTEGER NOT NULL,
  cupom_codigo TEXT NOT NULL,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE(user_id, marco)
);

CREATE INDEX IF NOT EXISTS idx_products_categoria ON products(categoria_id);
CREATE INDEX IF NOT EXISTS idx_orders_cliente ON orders(cliente_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_criado ON orders(criado_em);
CREATE INDEX IF NOT EXISTS idx_order_items_pedido ON order_items(pedido_id);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_hash ON refresh_tokens(token_hash);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_addresses_user ON addresses(user_id);
CREATE INDEX IF NOT EXISTS idx_loyalty_user ON loyalty_rewards(user_id);
'@

# ---------- loyaltyController ----------
New-File "src/controllers/loyaltyController.js" @'
import db from '../config/db.js';
import { randomBytes } from 'node:crypto';

const TAMANHO_MARCO = 100;
const VALOR_CUPOM = 15;
const MINIMO_COMPRA_CUPOM = 30;

function gerarCodigoCupom(userId, marco) {
  const sufixo = randomBytes(3).toString('hex').toUpperCase();
  return 'FID-' + userId + '-' + marco + '-' + sufixo;
}

export function verificarFidelidade(userId) {
  const totalGasto = db.prepare(
    "SELECT COALESCE(SUM(total), 0) as total FROM orders WHERE cliente_id = ? AND status = 'ENTREGUE'"
  ).get(userId).total;

  const marcosConquistados = Math.floor(totalGasto / TAMANHO_MARCO) * TAMANHO_MARCO;
  if (marcosConquistados === 0) return [];

  const resgatados = db.prepare('SELECT marco FROM loyalty_rewards WHERE user_id = ?').all(userId).map(r => r.marco);
  const novosCupons = [];

  for (let marco = TAMANHO_MARCO; marco <= marcosConquistados; marco += TAMANHO_MARCO) {
    if (resgatados.includes(marco)) continue;
    const codigo = gerarCodigoCupom(userId, marco);
    db.prepare('INSERT INTO coupons (codigo, tipo, valor, minimo_compra, ativo) VALUES (?, ?, ?, ?, 1)')
      .run(codigo, 'fixo', VALOR_CUPOM, MINIMO_COMPRA_CUPOM);
    db.prepare('INSERT INTO loyalty_rewards (user_id, marco, cupom_codigo) VALUES (?, ?, ?)')
      .run(userId, marco, codigo);
    novosCupons.push({ codigo, marco });
  }
  return novosCupons;
}

export function fidelidadeCliente(req, res) {
  const userId = req.user.id;
  const totalGasto = db.prepare(
    "SELECT COALESCE(SUM(total), 0) as total FROM orders WHERE cliente_id = ? AND status = 'ENTREGUE'"
  ).get(userId).total;

  const marcosConquistados = Math.floor(totalGasto / TAMANHO_MARCO) * TAMANHO_MARCO;
  const proximoMarco = marcosConquistados + TAMANHO_MARCO;
  const quantoFalta = Math.max(0, proximoMarco - totalGasto);

  const cupons = db.prepare(
    'SELECT lr.marco, lr.cupom_codigo, lr.criado_em, c.ativo, c.valor, c.minimo_compra ' +
    'FROM loyalty_rewards lr JOIN coupons c ON c.codigo = lr.cupom_codigo ' +
    'WHERE lr.user_id = ? ORDER BY lr.marco DESC'
  ).all(userId);

  res.json({
    total_gasto: totalGasto,
    marcos_conquistados: marcosConquistados,
    proximo_marco: proximoMarco,
    quanto_falta: quantoFalta,
    regra: { marco: TAMANHO_MARCO, valor_cupom: VALOR_CUPOM, minimo_compra: MINIMO_COMPRA_CUPOM },
    cupons
  });
}
'@

# ---------- routes/loyalty.js ----------
New-File "src/routes/loyalty.js" @'
import { Router } from 'express';
import { autenticar } from '../middleware/auth.js';
import { fidelidadeCliente } from '../controllers/loyaltyController.js';

const router = Router();
router.get('/', autenticar, fidelidadeCliente);

export default router;
'@

# ---------- orderController atualizado ----------
New-File "src/controllers/orderController.js" @'
import db from '../config/db.js';
import { validarCupomDb } from './couponController.js';
import { verificarFidelidade } from './loyaltyController.js';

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
  if (cupomAplicado) db.prepare('UPDATE coupons SET usos_atuais = usos_atuais + 1 WHERE id = ?').run(cupomAplicado.id);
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
  res.json({ pedidos: db.prepare('SELECT * FROM orders WHERE cliente_id = ? ORDER BY criado_em DESC').all(req.user.id) });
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
    const pedido = db.prepare('SELECT id, cliente_id FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);

    let cupons_fidelidade = [];
    if (status === 'ENTREGUE') {
      cupons_fidelidade = verificarFidelidade(pedido.cliente_id);
    }
    res.json({ id: Number(id), status, cupons_fidelidade });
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

# ---------- server.js ----------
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
import loyaltyRoutes from './routes/loyalty.js';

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
app.use('/api/fidelidade', loyaltyRoutes);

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

# ---------- Cozinha: HTML + JS + CSS ----------
New-File "public/admin/cozinha.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Modo cozinha - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/cozinha.css">
</head>
<body>
  <header class="cz-header">
    <div class="cz-header-left">
      <h1>Doce Gula <span>cozinha</span></h1>
      <p id="cz-resumo">Carregando...</p>
    </div>
    <div class="cz-header-right">
      <button id="cz-som" class="cz-btn-som">Som: OFF</button>
      <button id="cz-fullscreen" class="cz-btn-outline">Tela cheia</button>
      <a href="/admin/" class="cz-btn-outline">Sair</a>
    </div>
  </header>

  <main id="cz-lista" class="cz-lista" aria-live="polite">
    <p class="cz-loading">Carregando pedidos...</p>
  </main>

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>

  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-cozinha.js"></script>
</body>
</html>
'@

New-File "public/js/admin-cozinha.js" @'
const STATUS_PRIORIDADE = { PENDENTE: 0, CONFIRMADO: 1, EM_PREPARO: 2, PRONTO: 3 };
const STATUS_LABEL = { PENDENTE: 'Novo', CONFIRMADO: 'Confirmado', EM_PREPARO: 'Em preparo', PRONTO: 'Pronto' };
const PROXIMO = { PENDENTE: 'CONFIRMADO', CONFIRMADO: 'EM_PREPARO', EM_PREPARO: 'PRONTO', PRONTO: 'SAIU_ENTREGA' };

let audioCtx = null;
let ultimoPendentes = null;
let timer = null;

function tempoMinutos(data) {
  return Math.floor((Date.now() - new Date(data).getTime()) / 60000);
}

function classeTempo(data) {
  const min = tempoMinutos(data);
  if (min >= 15) return 'cz-tempo-vermelho';
  if (min >= 8) return 'cz-tempo-amarelo';
  return 'cz-tempo-verde';
}

function tocarSom() {
  if (!audioCtx) return;
  const osc = audioCtx.createOscillator();
  const gain = audioCtx.createGain();
  osc.connect(gain); gain.connect(audioCtx.destination);
  osc.frequency.value = 880; osc.type = 'sine';
  gain.gain.setValueAtTime(0.3, audioCtx.currentTime);
  gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + 0.6);
  osc.start(); osc.stop(audioCtx.currentTime + 0.6);
}

async function carregar(silencioso) {
  try {
    const data = await adminFetch('/pedidos');
    const ativos = data.pedidos
      .filter(p => ['PENDENTE', 'CONFIRMADO', 'EM_PREPARO', 'PRONTO'].includes(p.status))
      .sort((a, b) => {
        const pa = STATUS_PRIORIDADE[a.status] ?? 9;
        const pb = STATUS_PRIORIDADE[b.status] ?? 9;
        if (pa !== pb) return pa - pb;
        return new Date(a.criado_em) - new Date(b.criado_em);
      });

    const pendentes = ativos.filter(p => p.status === 'PENDENTE').length;
    if (!silencioso && ultimoPendentes !== null && pendentes > ultimoPendentes) {
      tocarSom();
      toast('Novo pedido na cozinha!', 'aviso');
    }
    ultimoPendentes = pendentes;

    renderizar(ativos);
  } catch (err) {
    if (!silencioso) document.getElementById('cz-lista').innerHTML = '<p class="cz-loading">Erro: ' + err.message + '</p>';
  }
}

function renderizar(pedidos) {
  document.getElementById('cz-resumo').textContent = pedidos.length + ' pedido' + (pedidos.length === 1 ? '' : 's') + ' ativo' + (pedidos.length === 1 ? '' : 's');
  const lista = document.getElementById('cz-lista');
  if (pedidos.length === 0) {
    lista.innerHTML = '<div class="cz-vazio"><div class="cz-vazio-icone">✓</div><h2>Tudo em dia!</h2><p>Nenhum pedido ativo no momento.</p></div>';
    return;
  }
  lista.innerHTML = pedidos.map(p => renderCard(p)).join('');
}

function renderCard(p) {
  const min = tempoMinutos(p.criado_em);
  const classe = classeTempo(p.criado_em);
  const itens = p.itens ? p.itens.map(i => '<li><strong>' + i.quantidade + 'x</strong> ' + i.produto_nome + (i.observacao ? ' <em>(' + i.observacao + ')</em>' : '') + '</li>').join('') : '<li>Carregando itens...</li>';
  const obs = p.observacao ? '<p class="cz-card-obs">Obs: ' + p.observacao + '</p>' : '';
  const proxLabel = p.status === 'PRONTO' ? 'Saiu pra entrega' : 'Avançar';
  return '<div class="cz-card ' + classe + '" data-pedido="' + p.id + '">' +
    '<div class="cz-card-top">' +
    '<span class="cz-card-numero">#' + p.id + '</span>' +
    '<span class="cz-card-tempo">' + min + 'min</span>' +
    '</div>' +
    '<span class="cz-card-status cz-status-' + p.status + '">' + (STATUS_LABEL[p.status] || p.status) + '</span>' +
    '<p class="cz-card-cliente">' + (p.cliente_nome || 'Cliente') + ' · ' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + '</p>' +
    '<ul class="cz-card-itens">' + itens + '</ul>' +
    obs +
    '<div class="cz-card-acoes">' +
    '<button class="cz-btn-avancar" onclick="avancar(' + p.id + ',\'' + p.status + '\')">' + proxLabel + ' →</button>' +
    '<button class="cz-btn-cancelar" onclick="cancelarPedido(' + p.id + ')">Cancelar</button>' +
    '</div></div>';
}

async function avancar(id, status) {
  const proximo = PROXIMO[status];
  if (!proximo) return;
  try {
    const r = await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    if (r && r.cupons_fidelidade && r.cupons_fidelidade.length > 0) {
      toast('Cliente ganhou ' + r.cupons_fidelidade.length + ' cupom(ns) de fidelidade!', 'sucesso');
    } else {
      toast('Pedido #' + id + ' avançado');
    }
    await carregar(true);
  } catch (err) { toast(err.message, 'erro'); }
}
window.avancar = avancar;

async function cancelarPedido(id) {
  if (!confirm('Cancelar pedido #' + id + '?')) return;
  try {
    await adminFetch('/pedidos/' + id + '/cancelar', { method: 'PATCH' });
    toast('Pedido cancelado');
    await carregar(true);
  } catch (err) { toast(err.message, 'erro'); }
}
window.cancelarPedido = cancelarPedido;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;

  const btnSom = document.getElementById('cz-som');
  const somAtivo = localStorage.getItem('cz_som_ativo') === '1';
  btnSom.textContent = 'Som: ' + (somAtivo ? 'ON' : 'OFF');
  if (somAtivo) {
    try { audioCtx = new (window.AudioContext || window.webkitAudioContext)(); } catch {}
  }
  btnSom.onclick = () => {
    if (localStorage.getItem('cz_som_ativo') === '1') {
      localStorage.setItem('cz_som_ativo', '0');
      btnSom.textContent = 'Som: OFF';
      audioCtx = null;
    } else {
      try {
        audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        localStorage.setItem('cz_som_ativo', '1');
        btnSom.textContent = 'Som: ON';
        tocarSom();
        toast('Som ativado');
      } catch { toast('Nao foi possivel ativar o som', 'erro'); }
    }
  };

  document.getElementById('cz-fullscreen').onclick = () => {
    if (!document.fullscreenElement) {
      document.documentElement.requestFullscreen().catch(() => {});
    } else {
      document.exitFullscreen().catch(() => {});
    }
  };

  carregar(true);
  timer = setInterval(() => carregar(true), 10000);
});
'@

New-File "public/css/cozinha.css" @'
:root {
  --primaria: #C9184A;
  --primaria-escura: #8B0F33;
  --secundaria: #E8892F;
  --acento: #FFC43D;
  --fundo: #1A110D;
  --card: #2A1D18;
  --texto: #FFF7EF;
  --texto-sec: #A69690;
  --borda: rgba(255,247,239,.1);
  --sucesso: #2FA36B;
  --erro: #D64545;
  --aviso: #E8A93F;
}

* { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: Inter, system-ui, sans-serif; background: var(--fundo); color: var(--texto); min-height: 100vh; }
button { font-family: inherit; cursor: pointer; border: none; }
.hidden { display: none !important; }

.cz-header {
  background: var(--card);
  border-bottom: 1px solid var(--borda);
  padding: 1rem 1.5rem;
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
  flex-wrap: wrap;
  position: sticky;
  top: 0;
  z-index: 50;
}
.cz-header-left h1 {
  font-family: Fraunces, serif;
  font-size: 1.6rem;
  font-weight: 900;
  color: var(--acento);
}
.cz-header-left h1 span { font-family: Inter; font-size: .75rem; color: var(--texto-sec); text-transform: uppercase; letter-spacing: .15em; margin-left: .5rem; font-weight: 600; }
.cz-header-left p { font-size: .9rem; color: var(--texto-sec); margin-top: .25rem; }
.cz-header-right { display: flex; gap: .5rem; flex-wrap: wrap; }
.cz-btn-som, .cz-btn-outline {
  padding: .6rem 1rem;
  border-radius: 10px;
  font-weight: 600;
  font-size: .9rem;
  background: transparent;
  color: var(--texto);
  border: 1px solid var(--borda);
  transition: background .15s;
}
.cz-btn-som:hover, .cz-btn-outline:hover { background: rgba(255,255,255,.05); }
.cz-btn-som.ativo { background: var(--sucesso); color: white; border-color: var(--sucesso); }

.cz-lista {
  padding: 1.5rem;
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(320px, 1fr));
  gap: 1rem;
}

.cz-card {
  background: var(--card);
  border-radius: 16px;
  padding: 1.25rem;
  border-left: 6px solid var(--texto-sec);
  display: flex;
  flex-direction: column;
  gap: .75rem;
}
.cz-tempo-verde { border-left-color: var(--sucesso); }
.cz-tempo-amarelo { border-left-color: var(--aviso); background: rgba(232,169,63,.06); }
.cz-tempo-vermelho { border-left-color: var(--erro); background: rgba(214,69,69,.1); }

.cz-card-top { display: flex; justify-content: space-between; align-items: center; }
.cz-card-numero { font-family: Fraunces, serif; font-size: 1.8rem; font-weight: 900; color: var(--acento); }
.cz-card-tempo { font-size: 1rem; font-weight: 700; padding: .25rem .65rem; border-radius: 999px; background: rgba(255,255,255,.08); }
.cz-tempo-verde .cz-card-tempo { color: var(--sucesso); }
.cz-tempo-amarelo .cz-card-tempo { color: var(--aviso); }
.cz-tempo-vermelho .cz-card-tempo { color: var(--erro); animation: pulse 1.2s infinite; }
@keyframes pulse { 0%,100% { opacity: 1; } 50% { opacity: .5; } }

.cz-card-status {
  display: inline-block;
  padding: .3rem .8rem;
  border-radius: 999px;
  font-size: .75rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: .04em;
  align-self: flex-start;
}
.cz-status-PENDENTE { background: rgba(232,169,63,.2); color: var(--aviso); }
.cz-status-CONFIRMADO { background: rgba(66,133,244,.2); color: #7EB6FF; }
.cz-status-EM_PREPARO { background: rgba(232,137,47,.25); color: var(--secundaria); }
.cz-status-PRONTO { background: rgba(47,163,107,.25); color: #5ED49B; }

.cz-card-cliente { font-size: .95rem; font-weight: 600; color: var(--texto); }
.cz-card-itens { list-style: none; display: flex; flex-direction: column; gap: .35rem; font-size: 1rem; }
.cz-card-itens li { color: var(--texto); }
.cz-card-itens em { color: var(--texto-sec); font-size: .85rem; }
.cz-card-obs { font-size: .85rem; color: var(--aviso); font-weight: 600; padding: .5rem; background: rgba(232,169,63,.1); border-radius: 8px; }

.cz-card-acoes { display: flex; gap: .5rem; margin-top: .5rem; }
.cz-btn-avancar {
  flex: 1;
  padding: 1rem;
  border-radius: 12px;
  background: var(--primaria);
  color: white;
  font-weight: 700;
  font-size: 1.05rem;
  transition: background .15s, transform .1s;
}
.cz-btn-avancar:hover { background: var(--primaria-escura); }
.cz-btn-avancar:active { transform: scale(.98); }
.cz-btn-cancelar {
  padding: 1rem;
  border-radius: 12px;
  background: transparent;
  color: var(--erro);
  border: 1px solid var(--erro);
  font-weight: 600;
}
.cz-btn-cancelar:hover { background: rgba(214,69,69,.15); }

.cz-vazio {
  grid-column: 1 / -1;
  text-align: center;
  padding: 5rem 2rem;
}
.cz-vazio-icone {
  font-size: 5rem;
  color: var(--sucesso);
  font-weight: 900;
  margin-bottom: 1rem;
}
.cz-vazio h2 { font-family: Fraunces, serif; font-size: 2rem; color: var(--texto); margin-bottom: .5rem; }
.cz-vazio p { color: var(--texto-sec); font-size: 1.1rem; }

.cz-loading {
  grid-column: 1 / -1;
  text-align: center;
  padding: 3rem;
  color: var(--texto-sec);
  font-size: 1.1rem;
}

.toast {
  position: fixed;
  bottom: 2rem;
  right: 2rem;
  padding: 1rem 1.5rem;
  border-radius: 12px;
  font-weight: 700;
  color: white;
  z-index: 200;
  box-shadow: 0 8px 24px rgba(0,0,0,.4);
  font-size: 1.05rem;
}
.toast.sucesso { background: var(--sucesso); }
.toast.erro { background: var(--erro); }
.toast.aviso { background: var(--aviso); }

@media (max-width: 640px) {
  .cz-header { padding: .75rem 1rem; }
  .cz-header-left h1 { font-size: 1.2rem; }
  .cz-lista { padding: 1rem; grid-template-columns: 1fr; }
  .toast { left: 1rem; right: 1rem; bottom: 1rem; }
}
'@

# ---------- Conta: aba Fidelidade ----------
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
  <link rel="stylesheet" href="/css/extra.css">
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <nav class="header-nav">
        <a href="/" class="btn btn-ghost">Cardápio</a>
        <button id="btn-carrinho" class="btn btn-carrinho">Carrinho <span id="carrinho-contador" class="contador hidden">0</span></button>
      </nav>
    </div>
  </header>

  <main class="container conta-main">
    <h1>Minha conta</h1>
    <div class="tabs" role="tablist">
      <button class="tab active" data-tab="pedidos" role="tab">Pedidos</button>
      <button class="tab" data-tab="fidelidade" role="tab">Fidelidade</button>
      <button class="tab" data-tab="enderecos" role="tab">Endereços</button>
      <button class="tab" data-tab="perfil" role="tab">Perfil</button>
    </div>

    <section id="tab-pedidos" class="tab-content active">
      <div id="lista-pedidos"><p class="loading">Carregando...</p></div>
    </section>

    <section id="tab-fidelidade" class="tab-content">
      <div class="fid-card">
        <h2>Programa de fidelidade</h2>
        <p class="fid-sub">A cada R$100 em pedidos entregues, você ganha um cupom de R$15.</p>
        <div class="fid-progresso"><div class="fid-bar" id="fid-bar"></div></div>
        <p class="fid-texto" id="fid-texto">Carregando...</p>
      </div>
      <h3 class="fid-titulo">Cupons conquistados</h3>
      <div id="fid-cupons"></div>
    </section>

    <section id="tab-enderecos" class="tab-content">
      <button class="btn btn-primario" id="btn-novo-endereco">+ Novo endereço</button>
      <div id="lista-enderecos"></div>
    </section>

    <section id="tab-perfil" class="tab-content">
      <div id="perfil-info"></div>
    </section>
  </main>

  <div id="modal-endereco" class="modal-overlay hidden">
    <div class="modal">
      <button class="btn-fechar modal-fechar" onclick="fecharEndereco()" type="button">X</button>
      <h2 id="end-titulo">Novo endereço</h2>
      <form id="form-endereco" class="form">
        <input type="hidden" id="end-id">
        <label>Rua <input type="text" id="end-rua" required></label>
        <div class="row">
          <label>Número <input type="text" id="end-numero" required></label>
          <label>Complemento <input type="text" id="end-complemento"></label>
        </div>
        <label>Bairro <input type="text" id="end-bairro" required></label>
        <div class="row">
          <label>Cidade <input type="text" id="end-cidade" required></label>
          <label>CEP <input type="text" id="end-cep" required></label>
        </div>
        <label style="flex-direction:row;align-items:center;gap:.5rem;font-weight:500">
          <input type="checkbox" id="end-padrao" style="width:auto"> Usar como padrão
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

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>

  <style>
    .fid-card { background: white; border-radius: 14px; padding: 1.75rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); margin-bottom: 1.5rem; }
    .fid-card h2 { font-family: Fraunces, serif; font-size: 1.4rem; color: var(--primaria); margin-bottom: .25rem; }
    .fid-sub { color: var(--texto-secundario); font-size: .9rem; margin-bottom: 1.25rem; }
    .fid-progresso { height: 16px; background: rgba(201,24,74,.12); border-radius: 999px; overflow: hidden; margin-bottom: .75rem; }
    .fid-bar { height: 100%; background: linear-gradient(90deg, var(--primaria), var(--secundaria)); transition: width .4s; border-radius: 999px; }
    .fid-texto { font-size: .95rem; color: var(--texto); font-weight: 600; }
    .fid-titulo { font-family: Fraunces, serif; font-size: 1.1rem; margin: 1.5rem 0 1rem; }
    .fid-cupom-card { background: white; border-radius: 12px; padding: 1.25rem; margin-bottom: .75rem; display: flex; justify-content: space-between; align-items: center; gap: 1rem; border-left: 4px solid var(--primaria); box-shadow: 0 1px 3px rgba(0,0,0,.05); }
    .fid-cupom-card strong { font-family: 'Courier New', monospace; font-size: 1.1rem; color: var(--primaria); }
    .fid-cupom-card small { display: block; color: var(--texto-secundario); font-size: .8rem; margin-top: .25rem; }
  </style>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/a11y.js"></script>
  <script src="/js/conta.js"></script>
</body>
</html>
'@

New-File "public/js/conta.js" @'
document.addEventListener('DOMContentLoaded', () => {
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  configurarTabs();
  carregarPedidos();
  carregarEnderecos();
  carregarPerfil();
  carregarFidelidade();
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
      lista.innerHTML = '<p class="pedido-vazio">Você ainda não fez pedidos. <a href="/" style="color:var(--primaria);font-weight:600">Ver cardápio</a></p>';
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
    for (const it of pedido.itens) {
      if (!it.produto_id) continue;
      try {
        const prod = await apiFetch('/produtos/' + it.produto_id);
        if (prod.produto.estoque >= it.quantidade) carrinho.adicionar(prod.produto, it.quantidade);
        else toast('Estoque insuficiente para ' + it.produto_nome, 'erro');
      } catch { toast('Produto ' + it.produto_nome + ' indisponível', 'erro'); }
    }
    toast('Carrinho recriado! Revise e finalize.');
    setTimeout(() => { location.href = '/checkout.html'; }, 800);
  } catch (e) { toast(e.message, 'erro'); }
}
window.pedirNovamente = pedirNovamente;

async function carregarFidelidade() {
  try {
    const data = await apiFetch('/fidelidade');
    const progresso = data.proximo_marco > 0 ? (data.total_gasto - data.marcos_conquistados) / data.regra.marco * 100 : 0;
    document.getElementById('fid-bar').style.width = Math.min(100, Math.max(0, progresso)) + '%';
    if (data.quanto_falta > 0) {
      document.getElementById('fid-texto').textContent =
        'R$ ' + data.total_gasto.toFixed(2).replace('.', ',') + ' gastos · faltam R$ ' +
        data.quanto_falta.toFixed(2).replace('.', ',') + ' para o próximo cupom de R$ ' + data.regra.valor_cupom.toFixed(2).replace('.', ',');
    } else {
      document.getElementById('fid-texto').textContent = 'Você já conquistou todos os cupons disponíveis!';
    }

    const cont = document.getElementById('fid-cupons');
    if (!data.cupons || data.cupons.length === 0) {
      cont.innerHTML = '<p class="pedido-vazio">Nenhum cupom conquistado ainda. Continue pedindo!</p>';
      return;
    }
    cont.innerHTML = data.cupons.map(c =>
      '<div class="fid-cupom-card">' +
      '<div><strong>' + c.cupom_codigo + '</strong>' +
      '<small>Cupom de R$ ' + c.valor.toFixed(2).replace('.', ',') + ' (mínimo R$ ' + c.minimo_compra.toFixed(2).replace('.', ',') + ') · conquistado em ' + new Date(c.criado_em).toLocaleDateString('pt-BR') + '</small></div>' +
      '<span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '" style="padding:.3rem .7rem;border-radius:999px;font-size:.75rem;font-weight:600;background:' + (c.ativo ? '#D9F2E4;color:#2FA36B' : '#F5E5E5;color:#D64545') + '">' + (c.ativo ? 'Ativo' : 'Inativo') + '</span>' +
      '</div>'
    ).join('');
  } catch (e) { document.getElementById('fid-texto').textContent = 'Erro: ' + e.message; }
}

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    const lista = document.getElementById('lista-enderecos');
    if (data.enderecos.length === 0) { lista.innerHTML = '<p class="pedido-vazio">Nenhum endereço salvo.</p>'; return; }
    lista.innerHTML = data.enderecos.map(e =>
      '<div class="endereco-card">' +
      '<div class="info"><strong>' + e.rua + ', ' + e.numero + (e.padrao ? '<span class="badge-padrao">Padrão</span>' : '') + '</strong>' +
      '<p>' + (e.complemento || '') + (e.complemento ? ' - ' : '') + e.bairro + ', ' + e.cidade + ' - CEP ' + e.cep + '</p></div>' +
      '<div class="acoes">' +
      (e.padrao ? '' : '<button class="btn-mini" onclick="definirPadrao(' + e.id + ')">Tornar padrão</button>') +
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
      toast('Endereço salvo');
      fecharEndereco();
      await carregarEnderecos();
    } catch (err) { toast(err.message, 'erro'); }
  });
}

async function abrirEndereco(id) {
  try {
    const data = await apiFetch('/enderecos');
    enderecosCache = data.enderecos;
  } catch {}
  const e = id ? enderecosCache.find(x => x.id === id) : null;
  document.getElementById('end-titulo').textContent = e ? 'Editar endereço' : 'Novo endereço';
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
async function definirPadrao(id) { try { await apiFetch('/enderecos/' + id + '/padrao', { method: 'PATCH' }); toast('Endereço padrão atualizado'); await carregarEnderecos(); } catch (e) { toast(e.message, 'erro'); } }
window.definirPadrao = definirPadrao;
async function deletarEndereco(id) { if (!confirm('Excluir este endereço?')) return; try { await apiFetch('/enderecos/' + id, { method: 'DELETE' }); toast('Excluído'); await carregarEnderecos(); } catch (e) { toast(e.message, 'erro'); } }
window.deletarEndereco = deletarEndereco;

function carregarPerfil() {
  const u = getUsuario();
  if (!u) return;
  document.getElementById('perfil-info').innerHTML =
    '<label>Nome <span>' + u.nome + '</span></label>' +
    '<label>Email <span>' + u.email + '</span></label>' +
    '<label>Telefone <span>' + (u.telefone || 'não informado') + '</span></label>' +
    '<label>Tipo de conta <span>' + (u.role === 'admin' ? 'Administrador' : 'Cliente') + '</span></label>' +
    '<button class="btn btn-secundario" onclick="if(confirm(\'Sair da conta?\')){logout();location.href=\'/\'}">Sair da conta</button>';
}
'@

# ---------- Testes ----------
New-File "tests/api-7b.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Modo cozinha', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('pagina carrega', async ({ page }) => {
    await page.goto('/admin/cozinha.html');
    await expect(page.locator('.cz-header h1')).toBeVisible();
    await expect(page.locator('#cz-lista')).toBeVisible();
  });

  test('mostra cards de pedidos ativos', async ({ page, request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;

    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Cozinha ' + Date.now(), preco: 10, estoque: 5 }
    });
    const prodId = (await prod.json()).produto.id;

    const email = 'coz-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Cozinha', email, senha: 'senha123' } });
    const clienteToken = (await reg.json()).token;

    await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });

    await page.goto('/admin/cozinha.html');
    await page.waitForSelector('.cz-card', { timeout: 8000 });
    expect(await page.locator('.cz-card').count()).toBeGreaterThan(0);
  });
});

test.describe('Fidelidade', () => {
  test('endpoint exige auth', async ({ request }) => {
    const res = await request.get('/api/fidelidade');
    expect([401, 403]).toContain(res.status());
  });

  test('cliente novo tem 0 gasto e proximo marco 100', async ({ request }) => {
    const email = 'fid-novo-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Novo', email, senha: 'senha123' } });
    const token = (await reg.json()).token;
    const res = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + token } });
    const data = await res.json();
    expect(data.total_gasto).toBe(0);
    expect(data.cupons.length).toBe(0);
    expect(data.proximo_marco).toBe(100);
    expect(data.quanto_falta).toBe(100);
  });

  test('cliente ganha cupom ao atingir R$100', async ({ request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;

    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Produto Fid ' + Date.now(), preco: 50, estoque: 10 }
    });
    const prodId = (await prod.json()).produto.id;

    const email = 'fid-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Fid', email, senha: 'senha123' } });
    const clienteToken = (await reg.json()).token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 3 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    const pedidoId = (await pedido.json()).pedido.id;

    const patch = await request.patch('/api/pedidos/' + pedidoId + '/status', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { status: 'ENTREGUE' }
    });
    expect(patch.ok()).toBeTruthy();
    const patchData = await patch.json();
    expect(patchData.cupons_fidelidade.length).toBeGreaterThan(0);

    const fid = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + clienteToken } });
    const fidData = await fid.json();
    expect(fidData.total_gasto).toBeGreaterThanOrEqual(100);
    expect(fidData.cupons.length).toBeGreaterThan(0);
    expect(fidData.cupons[0].cupom_codigo).toMatch(/^FID-/);
  });

  test('cupom de fidelidade pode ser aplicado no checkout', async ({ request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Produto Fid Checkout ' + Date.now(), preco: 50, estoque: 10 }
    });
    const prodId = (await prod.json()).produto.id;
    const email = 'fidck-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Fid Checkout', email, senha: 'senha123' } });
    const clienteToken = (await reg.json()).token;

    const pedido1 = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 3 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    const pedidoId = (await pedido1.json()).pedido.id;
    await request.patch('/api/pedidos/' + pedidoId + '/status', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { status: 'ENTREGUE' }
    });

    const fid = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + clienteToken } });
    const fidData = await fid.json();
    const codigoFid = fidData.cupons[0].cupom_codigo;

    const valid = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo: codigoFid, subtotal: 100 }
    });
    expect(valid.ok()).toBeTruthy();
    const validData = await valid.json();
    expect(validData.desconto).toBe(15);
  });
});
'@

Write-Host ""
Write-Host "Etapa 7B concluida: 11 arquivos." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test" -ForegroundColor Yellow
Write-Host "  3) Abra http://localhost:3000/admin/cozinha.html" -ForegroundColor Yellow