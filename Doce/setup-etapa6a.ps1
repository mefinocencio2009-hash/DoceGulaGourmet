# setup-etapa6a.ps1 - Etapa 6A: refresh token + enderecos + storageState
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---- Schema atualizado (add refresh_tokens) ----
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

CREATE INDEX IF NOT EXISTS idx_products_categoria ON products(categoria_id);
CREATE INDEX IF NOT EXISTS idx_orders_cliente ON orders(cliente_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_criado ON orders(criado_em);
CREATE INDEX IF NOT EXISTS idx_order_items_pedido ON order_items(pedido_id);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_hash ON refresh_tokens(token_hash);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_addresses_user ON addresses(user_id);
'@

# ---- jwt.js com refresh token ----
New-File "src/utils/jwt.js" @'
import 'dotenv/config';
import jwt from 'jsonwebtoken';
import { randomBytes, createHash } from 'node:crypto';
import db from '../config/db.js';

const SECRET = process.env.JWT_SECRET;
const EXPIRES_IN = process.env.JWT_EXPIRES_IN || '15m';
const REFRESH_DAYS = 7;

if (!SECRET) throw new Error('JWT_SECRET nao definido no .env');

export function gerarAccessToken(payload) {
  return jwt.sign(payload, SECRET, { expiresIn: EXPIRES_IN });
}

export function verificarToken(token) {
  return jwt.verify(token, SECRET);
}

// Refresh token opaco (string aleatoria). Hash SHA-256 guardado no banco.
function hashToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

export function gerarRefreshToken(userId) {
  const token = randomBytes(64).toString('hex');
  const expiraEm = new Date(Date.now() + REFRESH_DAYS * 24 * 60 * 60 * 1000).toISOString();
  db.prepare('INSERT INTO refresh_tokens (user_id, token_hash, expira_em) VALUES (?, ?, ?)').run(userId, hashToken(token), expiraEm);
  return { token, expiraEm };
}

export function verificarRefreshToken(token) {
  const hash = hashToken(token);
  const row = db.prepare('SELECT * FROM refresh_tokens WHERE token_hash = ?').get(hash);
  if (!row) return null;
  if (new Date(row.expira_em) < new Date()) {
    db.prepare('DELETE FROM refresh_tokens WHERE id = ?').run(row.id);
    return null;
  }
  return row;
}

export function revogarRefreshToken(token) {
  db.prepare('DELETE FROM refresh_tokens WHERE token_hash = ?').run(hashToken(token));
}

export function revogarTodosDoUsuario(userId) {
  db.prepare('DELETE FROM refresh_tokens WHERE user_id = ?').run(userId);
}
'@

# ---- authController atualizado ----
New-File "src/controllers/authController.js" @'
import db from '../config/db.js';
import { hashPassword, verifyPassword } from '../utils/password.js';
import { gerarAccessToken, gerarRefreshToken, verificarRefreshToken, revogarRefreshToken } from '../utils/jwt.js';

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function respostaAuth(user) {
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  const { token: refresh_token } = gerarRefreshToken(user.id);
  return { user: { id: user.id, nome: user.nome, email: user.email, telefone: user.telefone, role: user.role }, token, refresh_token };
}

export async function registrar(req, res, next) {
  try {
    const { nome, email, telefone, senha } = req.body || {};
    if (!nome || !email || !senha) return res.status(400).json({ erro: 'Nome, email e senha sao obrigatorios' });
    if (!EMAIL_REGEX.test(email)) return res.status(400).json({ erro: 'Email invalido' });
    if (senha.length < 6) return res.status(400).json({ erro: 'Senha deve ter no minimo 6 caracteres' });

    const emailNorm = email.toLowerCase().trim();
    if (db.prepare('SELECT id FROM users WHERE email = ?').get(emailNorm)) {
      return res.status(409).json({ erro: 'Email ja cadastrado' });
    }

    const senha_hash = await hashPassword(senha);
    const info = db.prepare("INSERT INTO users (nome, email, telefone, senha_hash, role) VALUES (?, ?, ?, ?, 'cliente')")
      .run(nome.trim(), emailNorm, telefone || null, senha_hash);
    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(info.lastInsertRowid);
    return res.status(201).json(respostaAuth(user));
  } catch (err) { next(err); }
}

export async function login(req, res, next) {
  try {
    const { email, senha } = req.body || {};
    if (!email || !senha) return res.status(400).json({ erro: 'Email e senha sao obrigatorios' });
    const user = db.prepare('SELECT * FROM users WHERE email = ?').get(email.toLowerCase().trim());
    if (!user) return res.status(401).json({ erro: 'Credenciais invalidas' });
    const ok = await verifyPassword(senha, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Credenciais invalidas' });
    return res.json(respostaAuth(user));
  } catch (err) { next(err); }
}

export function refresh(req, res) {
  const { refresh_token } = req.body || {};
  if (!refresh_token) return res.status(400).json({ erro: 'refresh_token obrigatorio' });
  const row = verificarRefreshToken(refresh_token);
  if (!row) return res.status(401).json({ erro: 'Refresh token invalido ou expirado' });
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(row.user_id);
  if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  return res.json({ token, user: { id: user.id, nome: user.nome, email: user.email, telefone: user.telefone, role: user.role } });
}

export function logout(req, res) {
  const { refresh_token } = req.body || {};
  if (refresh_token) revogarRefreshToken(refresh_token);
  res.json({ ok: true });
}

export function me(req, res) {
  const user = db.prepare('SELECT id, nome, email, telefone, role, criado_em FROM users WHERE id = ?').get(req.user.id);
  if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });
  return res.json({ user });
}
'@

# ---- addressController ----
New-File "src/controllers/addressController.js" @'
import db from '../config/db.js';

function validar(body) {
  const erros = [];
  if (!body.rua?.trim()) erros.push('Rua obrigatoria');
  if (!body.numero?.trim()) erros.push('Numero obrigatorio');
  if (!body.bairro?.trim()) erros.push('Bairro obrigatorio');
  if (!body.cidade?.trim()) erros.push('Cidade obrigatoria');
  if (!body.cep?.trim()) erros.push('CEP obrigatorio');
  return erros;
}

export function listar(req, res) {
  const rows = db.prepare('SELECT * FROM addresses WHERE user_id = ? ORDER BY padrao DESC, id DESC').all(req.user.id);
  res.json({ enderecos: rows });
}

export function criar(req, res, next) {
  try {
    const erros = validar(req.body);
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });
    const { rua, numero, bairro, cidade, cep, complemento, padrao } = req.body;

    const tx = db.transaction(() => {
      const count = db.prepare('SELECT COUNT(*) as t FROM addresses WHERE user_id = ?').get(req.user.id).t;
      const marcarPadrao = padrao === true || count === 0 ? 1 : 0;
      if (marcarPadrao) db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
      const info = db.prepare('INSERT INTO addresses (user_id, rua, numero, bairro, cidade, cep, complemento, padrao) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(req.user.id, rua.trim(), numero.trim(), bairro.trim(), cidade.trim(), cep.trim(), complemento?.trim() || null, marcarPadrao);
      return db.prepare('SELECT * FROM addresses WHERE id = ?').get(info.lastInsertRowid);
    });
    res.status(201).json({ endereco: tx() });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM addresses WHERE id = ? AND user_id = ?').get(id, req.user.id);
    if (!atual) return res.status(404).json({ erro: 'Endereco nao encontrado' });

    const body = req.body;
    const erros = validar({ ...atual, ...body });
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });

    const rua = body.rua?.trim() ?? atual.rua;
    const numero = body.numero?.trim() ?? atual.numero;
    const bairro = body.bairro?.trim() ?? atual.bairro;
    const cidade = body.cidade?.trim() ?? atual.cidade;
    const cep = body.cep?.trim() ?? atual.cep;
    const complemento = body.complemento !== undefined ? (body.complemento?.trim() || null) : atual.complemento;

    const tx = db.transaction(() => {
      db.prepare('UPDATE addresses SET rua = ?, numero = ?, bairro = ?, cidade = ?, cep = ?, complemento = ? WHERE id = ?')
        .run(rua, numero, bairro, cidade, cep, complemento, id);
      if (body.padrao === true) {
        db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
        db.prepare('UPDATE addresses SET padrao = 1 WHERE id = ?').run(id);
      }
      return db.prepare('SELECT * FROM addresses WHERE id = ?').get(id);
    });
    res.json({ endereco: tx() });
  } catch (err) { next(err); }
}

export function deletar(req, res) {
  const { id } = req.params;
  const info = db.prepare('DELETE FROM addresses WHERE id = ? AND user_id = ?').run(id, req.user.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Endereco nao encontrado' });
  res.status(204).end();
}

export function definirPadrao(req, res) {
  const { id } = req.params;
  const atual = db.prepare('SELECT id FROM addresses WHERE id = ? AND user_id = ?').get(id, req.user.id);
  if (!atual) return res.status(404).json({ erro: 'Endereco nao encontrado' });
  const tx = db.transaction(() => {
    db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
    db.prepare('UPDATE addresses SET padrao = 1 WHERE id = ?').run(id);
  });
  tx();
  res.json({ ok: true });
}
'@

# ---- routes/addresses.js ----
New-File "src/routes/addresses.js" @'
import { Router } from 'express';
import { autenticar } from '../middleware/auth.js';
import { listar, criar, atualizar, deletar, definirPadrao } from '../controllers/addressController.js';

const router = Router();
router.use(autenticar);
router.get('/', listar);
router.post('/', criar);
router.put('/:id', atualizar);
router.patch('/:id/padrao', definirPadrao);
router.delete('/:id', deletar);

export default router;
'@

# ---- routes/auth.js atualizado ----
New-File "src/routes/auth.js" @'
import { Router } from 'express';
import { registrar, login, refresh, logout, me } from '../controllers/authController.js';
import { autenticar } from '../middleware/auth.js';
import { authLimiter } from '../middleware/rateLimit.js';

const router = Router();
router.post('/register', authLimiter, registrar);
router.post('/login', authLimiter, login);
router.post('/refresh', refresh);
router.post('/logout', logout);
router.get('/me', autenticar, me);

export default router;
'@

# ---- server.js atualizado ----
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
app.use('/api/admin', adminRoutes);
app.use('/api/enderecos', addressRoutes);

app.use(express.static(join(__dirname, '..', 'public')));

app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', servico: 'Doce Gula API', versao: '1.0.0', ambiente: process.env.NODE_ENV || 'development', timestamp: new Date().toISOString() });
});

app.get('/admin', (req, res) => res.redirect('/admin/'));
app.get('/', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'index.html')));
app.get('/checkout.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'checkout.html')));
app.get('/pedido.html', (req, res) => res.sendFile(join(__dirname, '..', 'public', 'pedido.html')));

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Admin: http://localhost:${PORT}/admin/`);
});
'@

# ---- public/js/api.js com refresh automatico ----
New-File "public/js/api.js" @'
const API_BASE = '/api';

function getToken() { return localStorage.getItem('token'); }
function setToken(t) { localStorage.setItem('token', t); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function setRefreshToken(t) { localStorage.setItem('refresh_token', t); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function setUsuario(u) { localStorage.setItem('usuario', JSON.stringify(u)); }
function logout() {
  const rt = getRefreshToken();
  if (rt) {
    fetch(API_BASE + '/auth/logout', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh_token: rt })
    }).catch(() => {});
  }
  localStorage.removeItem('token');
  localStorage.removeItem('refresh_token');
  localStorage.removeItem('usuario');
}

let refreshPromessa = null;
async function tentarRefresh() {
  if (refreshPromessa) return refreshPromessa;
  const rt = getRefreshToken();
  if (!rt) return null;
  refreshPromessa = (async () => {
    try {
      const res = await fetch(API_BASE + '/auth/refresh', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: rt })
      });
      if (!res.ok) { logout(); return null; }
      const data = await res.json();
      setToken(data.token);
      if (data.user) setUsuario(data.user);
      return data.token;
    } catch { return null; }
    finally { setTimeout(() => { refreshPromessa = null; }, 500); }
  })();
  return refreshPromessa;
}

async function apiFetch(path, options = {}, _tentou = false) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch(API_BASE + path, Object.assign({}, options, { headers }));

  // 401 -> tenta refresh, refaz uma vez
  if (res.status === 401 && !_tentou && getRefreshToken()) {
    const novo = await tentarRefresh();
    if (novo) return apiFetch(path, options, true);
    logout();
  }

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

# ---- public/js/admin-common.js com refresh ----
New-File "public/js/admin-common.js" @'
function getToken() { return localStorage.getItem('token'); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function logout() {
  const rt = getRefreshToken();
  if (rt) {
    fetch('/api/auth/logout', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh_token: rt })
    }).catch(() => {});
  }
  localStorage.removeItem('token');
  localStorage.removeItem('refresh_token');
  localStorage.removeItem('usuario');
  location.href = '/admin/login.html';
}

let _refreshPromessa = null;
async function _tentarRefresh() {
  if (_refreshPromessa) return _refreshPromessa;
  const rt = getRefreshToken();
  if (!rt) return null;
  _refreshPromessa = (async () => {
    try {
      const res = await fetch('/api/auth/refresh', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: rt })
      });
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
    logout();
    return;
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
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' }
  ];
  const el = document.getElementById('sidebar');
  if (!el) return;
  const user = getUsuario();
  el.innerHTML =
    '<div class="sidebar-logo">Doce Gula <span>admin</span></div>' +
    '<nav class="sidebar-nav">' +
    links.map(l => '<a href="' + l.href + '" class="' + (l.key === ativo ? 'active' : '') + '"><span class="nav-icone">' + l.icon + '</span> ' + l.label + '</a>').join('') +
    '</nav>' +
    '<div class="sidebar-footer">' +
    '<div class="sidebar-user">' + (user ? user.nome : 'Admin') + '</div>' +
    '<button class="btn-sair">Sair</button>' +
    '</div>';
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
});
document.addEventListener('click', (e) => {
  if (e.target.matches('.btn-sair')) { e.preventDefault(); logout(); }
});

window.logout = logout;
'@

# ---- admin-login.js salva refresh ----
New-File "public/js/admin-login.js" @'
document.addEventListener('DOMContentLoaded', () => {
  const user = getUsuario();
  if (user && user.role === 'admin') { location.href = '/admin/'; return; }

  document.getElementById('form-login').addEventListener('submit', async (e) => {
    e.preventDefault();
    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Entrando...';
    try {
      const data = await adminFetch('/auth/login', {
        method: 'POST',
        body: { email: document.getElementById('email').value, senha: document.getElementById('senha').value }
      });
      if (data.user.role !== 'admin') throw new Error('Esta conta nao e de administrador');
      localStorage.setItem('token', data.token);
      if (data.refresh_token) localStorage.setItem('refresh_token', data.refresh_token);
      localStorage.setItem('usuario', JSON.stringify(data.user));
      location.href = '/admin/';
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Entrar';
    }
  });
});
'@

# ---- app.js e checkout.js: salvar refresh token no login/cadastro ----
# Como o app.js e checkout.js usam apiFetch e ele faz refresh automatico, so precisamos
# garantir que quando fazem login, guardem o refresh_token. Vou atualizar app.js pontualmente.

# ---- Playwright: storageState + setup ----
New-File "tests/auth.setup.js" @'
import { test as setup } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';

const ADMIN_STATE = '.auth/admin.json';

setup('autenticar como admin', async ({ page }) => {
  mkdirSync(dirname(ADMIN_STATE), { recursive: true });
  await page.goto('/admin/login.html');
  await page.fill('#email', 'admin@docegula.com');
  await page.fill('#senha', 'admin123');
  await page.click('button[type="submit"]');
  await page.waitForURL('**/admin/', { timeout: 10000 });
  await page.context().storageState({ path: ADMIN_STATE });
});
'@

New-File "playwright.config.js" @'
import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  timeout: 30000,
  fullyParallel: false,
  workers: 1,
  reporter: 'list',
  use: {
    baseURL: 'http://localhost:3000',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure'
  },
  projects: [
    { name: 'setup', testMatch: /.*\.setup\.js/ },
    {
      name: 'chromium',
      use: { browserName: 'chromium' },
      dependencies: ['setup']
    }
  ],
  webServer: {
    command: 'npm run dev',
    url: 'http://localhost:3000/api/health',
    reuseExistingServer: true,
    timeout: 30000,
    stdout: 'ignore',
    stderr: 'pipe'
  }
});
'@

# ---- smoke.spec.js: usa storageState nos testes de admin ----
New-File "tests/smoke.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('API', () => {
  test('health check responde ok', async ({ request }) => {
    const res = await request.get('/api/health');
    expect(res.ok()).toBeTruthy();
    expect((await res.json()).status).toBe('ok');
  });
  test('produtos publicos carregam', async ({ request }) => {
    const res = await request.get('/api/produtos');
    expect(res.ok()).toBeTruthy();
    expect(Array.isArray((await res.json()).produtos)).toBeTruthy();
  });
  test('categorias publicas carregam', async ({ request }) => {
    const res = await request.get('/api/categorias');
    expect(res.ok()).toBeTruthy();
    expect(Array.isArray((await res.json()).categorias)).toBeTruthy();
  });
  test('rota admin sem token retorna 401', async ({ request }) => {
    const res = await request.get('/api/admin/stats/kpis');
    expect(res.status()).toBe(401);
  });
});

test.describe('Site do cliente', () => {
  test('home carrega com logo e hero', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.logo')).toContainText('Doce Gula');
    await expect(page.locator('.hero-section h1')).toBeVisible();
  });
  test('catalogo carrega produtos', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card, .carrinho-vazio', { timeout: 8000 });
    const cards = await page.locator('.produto-card').count();
    const vazio = await page.locator('.carrinho-vazio').count();
    expect(cards + vazio).toBeGreaterThan(0);
  });
  test('botao Carrinho abre o drawer', async ({ page }) => {
    await page.goto('/');
    await page.click('#btn-carrinho');
    await expect(page.locator('#carrinho-drawer')).toBeVisible();
  });
  test('botao Entrar abre modal de login', async ({ page }) => {
    await page.goto('/');
    await page.click('#btn-login');
    await expect(page.locator('#login-modal')).toBeVisible();
  });
});

test.describe('Login admin (sem storageState, testa o fluxo)', () => {
  test('login de admin funciona e retorna refresh_token', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', ADMIN.email);
    await page.fill('#senha', ADMIN.senha);
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });
    const tokens = await page.evaluate(() => ({
      token: localStorage.getItem('token'),
      refresh: localStorage.getItem('refresh_token')
    }));
    expect(tokens.token).toBeTruthy();
    expect(tokens.refresh).toBeTruthy();
  });
});

test.describe('Admin (com storageState)', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar mostra nome e botao Sair', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-user')).toContainText('Admin Doce Gula');
    await expect(page.locator('.btn-sair')).toBeVisible();
  });

  test('sidebar navega para todas as paginas', async ({ page }) => {
    await page.goto('/admin/');
    await page.click('.sidebar-nav a:has-text("Pedidos")');
    await page.waitForURL('**/admin/pedidos.html');
    await page.click('.sidebar-nav a:has-text("Produtos")');
    await page.waitForURL('**/admin/produtos.html');
    await page.click('.sidebar-nav a:has-text("Categorias")');
    await page.waitForURL('**/admin/categorias.html');
    await page.click('.sidebar-nav a:has-text("Dashboard")');
    await page.waitForURL('**/admin/');
  });

  test('dashboard: KPIs carregam dados', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('#kpi-pedidos')).not.toHaveText('-', { timeout: 5000 });
    await expect(page.locator('#kpi-faturamento')).not.toHaveText('-', { timeout: 5000 });
  });

  test('dashboard: 3 graficos renderizam', async ({ page }) => {
    await page.goto('/admin/');
    await page.waitForSelector('#chart-vendas', { timeout: 5000 });
    await expect(page.locator('#chart-vendas')).toBeVisible();
    await expect(page.locator('#chart-top')).toBeVisible();
    await expect(page.locator('#chart-categorias')).toBeVisible();
  });

  test('pedidos: kanban tem 6 colunas', async ({ page }) => {
    await page.goto('/admin/pedidos.html');
    await expect(page.locator('.kanban-col')).toHaveCount(6);
  });

  test('pedidos: modal abre e fecha com X', async ({ page }) => {
    await page.goto('/admin/pedidos.html');
    const cards = await page.locator('.kanban-card').count();
    if (cards === 0) { test.skip(); return; }
    await page.locator('.kanban-card').first().click();
    await expect(page.locator('#modal-pedido')).toBeVisible();
    await page.locator('#modal-pedido .btn-fechar').click();
    await expect(page.locator('#modal-pedido')).toBeHidden();
  });

  test('produtos: botao Novo produto abre modal', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('produtos: X fecha o modal', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('produtos: tabela carrega', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.waitForSelector('#tbody-produtos tr', { timeout: 5000 });
    expect(await page.locator('#tbody-produtos tr').count()).toBeGreaterThan(0);
  });

  test('categorias: botao Nova categoria abre modal', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('categorias: X fecha o modal', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('categorias: tabela carrega', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.waitForSelector('#tbody-cats tr', { timeout: 5000 });
    expect(await page.locator('#tbody-cats tr').count()).toBeGreaterThan(0);
  });

  test('botao Sair faz logout', async ({ page }) => {
    await page.goto('/admin/');
    await page.click('.btn-sair');
    await page.waitForURL('**/admin/login.html');
    const token = await page.evaluate(() => localStorage.getItem('token'));
    expect(token).toBeNull();
  });
});
'@

# ---- tests/api-6a.spec.js: testes novos de refresh + enderecos ----
New-File "tests/api-6a.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Refresh token', () => {
  test('login retorna access + refresh', async ({ request }) => {
    const res = await request.post('/api/auth/login', { data: ADMIN });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.token).toBeTruthy();
    expect(data.refresh_token).toBeTruthy();
  });

  test('refresh valido gera novo access token', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: login.refresh_token } });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.token).toBeTruthy();
    expect(data.token).not.toBe(login.token);
  });

  test('refresh invalido retorna 401', async ({ request }) => {
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: 'invalido' } });
    expect(res.status()).toBe(401);
  });

  test('logout revoga refresh token', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    await request.post('/api/auth/logout', { data: { refresh_token: login.refresh_token } });
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: login.refresh_token } });
    expect(res.status()).toBe(401);
  });
});

test.describe('Enderecos (precisa de cliente)', () => {
  let clienteToken = null;

  test.beforeAll(async ({ request }) => {
    const email = 'cli-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', {
      data: { nome: 'Cliente Endereco', email, senha: 'senha123' }
    });
    if (reg.ok()) {
      const data = await reg.json();
      clienteToken = data.token;
    }
  });

  test('sem token retorna 401', async ({ request }) => {
    const res = await request.get('/api/enderecos');
    expect(res.status()).toBe(401);
  });

  test('cliente cria endereco', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.post('/api/enderecos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { rua: 'Rua A', numero: '123', bairro: 'Centro', cidade: 'SP', cep: '01000-000' }
    });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.endereco.rua).toBe('Rua A');
    expect(data.endereco.padrao).toBe(1);
  });

  test('lista enderecos do cliente', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.get('/api/enderecos', { headers: { Authorization: 'Bearer ' + clienteToken } });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(Array.isArray(data.enderecos)).toBeTruthy();
  });

  test('validacao: falta rua', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.post('/api/enderecos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { numero: '1', bairro: 'B', cidade: 'C', cep: '01000-000' }
    });
    expect(res.status()).toBe(400);
  });
});
'@

# ---- Atualiza app.js do cliente: salva refresh_token no login/cadastro ----
$appPath = Join-Path (Get-Location) "public\js\app.js"
if (Test-Path $appPath) {
    $content = Get-Content $appPath -Raw
    # Substitui setToken(data.token); setUsuario(data.user); por versao com refresh
    $content = $content -replace 'setToken\(data\.token\); setUsuario\(data\.user\);', 'setToken(data.token); if (data.refresh_token) setRefreshToken(data.refresh_token); setUsuario(data.user);'
    [System.IO.File]::WriteAllText($appPath, $content, $utf8)
    Write-Host "OK  public/js/app.js (salva refresh_token)" -ForegroundColor Green
}

# ---- Adiciona "logout" no botao Sair do site cliente ----
# app.js: configurarHeader quando clica Sair faz logout() - ja faz. Mas logout() em api.js agora chama API.

Write-Host ""
Write-Host "Etapa 6A concluida!" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test" -ForegroundColor Yellow