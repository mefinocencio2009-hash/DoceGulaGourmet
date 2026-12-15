# fix-etapa5.ps1 - Corrige CSP + sidebar + adiciona fallback de fechar modal
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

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

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;

app.set('trust proxy', 1);

// FIX: scriptSrcAttr precisa ser liberado alem de scriptSrc
// para permitir onclick="..." inline no HTML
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

# admin-common.js com fallback de fechar modal (defesa em profundidade)
New-File "public/js/admin-common.js" @'
function getToken() { return localStorage.getItem('token'); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function logout() { localStorage.removeItem('token'); localStorage.removeItem('usuario'); location.href = '/admin/login.html'; }

async function adminFetch(path, options = {}) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch('/api' + path, Object.assign({}, options, { headers }));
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
  // Fallback: Sair via event delegation (nao depende de onclick inline)
  el.querySelector('.btn-sair').addEventListener('click', logout);
}

function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) {
    el = document.createElement('div');
    el.id = 'toast';
    el.className = 'toast hidden';
    document.body.appendChild(el);
  }
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}

function fmtPreco(v) { return 'R$ ' + Number(v).toFixed(2).replace('.', ','); }
function fmtData(s) { return new Date(s).toLocaleString('pt-BR'); }

// Fallback global: fecha qualquer modal quando clica em .btn-fechar
// (funciona mesmo se inline onclick estiver bloqueado por CSP)
document.addEventListener('click', (e) => {
  if (e.target.closest('.btn-fechar')) {
    const modal = e.target.closest('.modal-overlay');
    if (modal) modal.classList.add('hidden');
  }
});

// Fallback global: botao "Sair" (caso alguem adicione um sem listener)
document.addEventListener('click', (e) => {
  if (e.target.matches('.btn-sair')) {
    e.preventDefault();
    logout();
  }
});

window.logout = logout;
'@

# admin.css com sidebar sticky/full-height (garante footer visivel)
New-File "public/css/admin.css" @'
:root {
  --primaria: #C9184A;
  --primaria-escura: #8B0F33;
  --secundaria: #E8892F;
  --acento: #FFC43D;
  --fundo: #F7F7F8;
  --card: #FFFFFF;
  --texto: #2E1A16;
  --texto-sec: #6E6E73;
  --borda: #E5E5EA;
  --sucesso: #2FA36B;
  --erro: #D64545;
  --aviso: #E8A93F;
  --sidebar-bg: #1F1410;
  --sidebar-hover: #2E1F1A;
}

* { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: Inter, system-ui, sans-serif; background: var(--fundo); color: var(--texto); line-height: 1.5; min-height: 100vh; }
a { color: inherit; text-decoration: none; }
button { font-family: inherit; cursor: pointer; border: none; background: none; }
.hidden { display: none !important; }

.admin-layout { display: grid; grid-template-columns: 240px 1fr; min-height: 100vh; }
#sidebar {
  background: var(--sidebar-bg);
  color: #F5EDE7;
  display: flex;
  flex-direction: column;
  position: sticky;
  top: 0;
  height: 100vh;
  overflow-y: auto;
  overflow-x: hidden;
}
.sidebar-logo { padding: 1.5rem 1.25rem; font-family: Fraunces, serif; font-weight: 900; font-size: 1.4rem; color: var(--acento); border-bottom: 1px solid rgba(255,255,255,.08); flex-shrink: 0; }
.sidebar-logo span { font-size: .7rem; color: rgba(255,255,255,.5); font-weight: 600; letter-spacing: .1em; text-transform: uppercase; margin-left: .25rem; }
.sidebar-nav { flex: 1; padding: 1rem 0; display: flex; flex-direction: column; }
.sidebar-nav a { padding: .85rem 1.25rem; display: flex; align-items: center; gap: .75rem; font-size: .95rem; color: rgba(255,255,255,.75); transition: background .15s, color .15s; }
.sidebar-nav a:hover { background: var(--sidebar-hover); color: white; }
.sidebar-nav a.active { background: var(--primaria); color: white; font-weight: 600; }
.nav-icone { width: 28px; height: 28px; border-radius: 6px; background: rgba(255,255,255,.08); display: flex; align-items: center; justify-content: center; font-weight: 700; font-size: .85rem; flex-shrink: 0; }
.sidebar-nav a.active .nav-icone { background: rgba(255,255,255,.2); }
.sidebar-footer { padding: 1rem 1.25rem; border-top: 1px solid rgba(255,255,255,.08); flex-shrink: 0; }
.sidebar-user { font-size: .85rem; color: rgba(255,255,255,.7); margin-bottom: .5rem; word-break: break-word; }
.btn-sair { color: var(--acento); font-weight: 600; font-size: .9rem; }

.admin-main { padding: 2rem; overflow-x: auto; min-width: 0; }
.admin-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 2rem; gap: 1rem; flex-wrap: wrap; }
.admin-header h1 { font-family: Fraunces, serif; font-size: 1.8rem; font-weight: 900; }
.admin-header .subtitulo { color: var(--texto-sec); font-size: .9rem; }

.btn-admin { padding: .65rem 1.2rem; border-radius: 10px; font-weight: 600; font-size: .9rem; transition: opacity .15s, background .15s; }
.btn-admin:disabled { opacity: .5; cursor: not-allowed; }
.btn-admin-primary { background: var(--primaria); color: white; }
.btn-admin-primary:hover:not(:disabled) { background: var(--primaria-escura); }
.btn-admin-sec { background: white; border: 1px solid var(--borda); color: var(--texto); }
.btn-admin-sec:hover { background: var(--fundo); }
.btn-admin-danger { background: var(--erro); color: white; }
.btn-admin-sm { padding: .4rem .8rem; font-size: .82rem; }

.kpi-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 1rem; margin-bottom: 2rem; }
.kpi-card { background: var(--card); border-radius: 14px; padding: 1.25rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); }
.kpi-label { font-size: .8rem; color: var(--texto-sec); text-transform: uppercase; letter-spacing: .05em; font-weight: 600; margin-bottom: .5rem; }
.kpi-valor { font-size: 1.8rem; font-weight: 900; color: var(--texto); font-family: Fraunces, serif; }
.kpi-valor.destaque { color: var(--primaria); }

.chart-card { background: var(--card); border-radius: 14px; padding: 1.5rem; box-shadow: 0 1px 3px rgba(0,0,0,.05); margin-bottom: 1.5rem; }
.chart-card h2 { font-size: 1rem; font-weight: 700; margin-bottom: 1rem; color: var(--texto); }
.chart-wrap { position: relative; height: 260px; }

.tabela-wrap { background: var(--card); border-radius: 14px; overflow: hidden; box-shadow: 0 1px 3px rgba(0,0,0,.05); }
table { width: 100%; border-collapse: collapse; }
th { text-align: left; padding: .9rem 1rem; font-size: .8rem; text-transform: uppercase; letter-spacing: .05em; color: var(--texto-sec); background: #FAFAFB; border-bottom: 1px solid var(--borda); font-weight: 700; }
td { padding: .9rem 1rem; border-bottom: 1px solid var(--borda); font-size: .9rem; }
tr:last-child td { border-bottom: none; }
tr:hover td { background: #FAFAFB; }
.celula-produto { display: flex; align-items: center; gap: .75rem; }
.thumb { width: 40px; height: 40px; border-radius: 8px; background: linear-gradient(135deg, #FFE4C4, #FFC9D9); display: flex; align-items: center; justify-content: center; font-family: Fraunces, serif; font-weight: 900; color: var(--primaria); font-size: .9rem; overflow: hidden; flex-shrink: 0; }
.thumb img { width: 100%; height: 100%; object-fit: cover; }
.badge-status { display: inline-block; padding: .2rem .6rem; border-radius: 999px; font-size: .75rem; font-weight: 600; }
.badge-ativo { background: #D9F2E4; color: var(--sucesso); }
.badge-inativo { background: #F5E5E5; color: var(--erro); }
.badge-estoque { background: #FFF2D9; color: var(--aviso); }
.acoes { display: flex; gap: .4rem; flex-wrap: wrap; }

.kanban { display: grid; grid-template-columns: repeat(6, minmax(240px, 1fr)); gap: 1rem; overflow-x: auto; padding-bottom: 1rem; }
.kanban-col { background: #F0F0F3; border-radius: 14px; display: flex; flex-direction: column; min-height: 400px; }
.kanban-col-header { padding: .85rem 1rem; font-weight: 700; font-size: .85rem; display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid var(--borda); }
.kanban-col-count { background: white; padding: .1rem .5rem; border-radius: 999px; font-size: .75rem; color: var(--texto-sec); }
.kanban-col-body { flex: 1; padding: .75rem; display: flex; flex-direction: column; gap: .65rem; min-height: 100px; }
.kanban-col-body.drag-over { background: rgba(201,24,74,.05); }
.kanban-card { background: white; border-radius: 10px; padding: .85rem; box-shadow: 0 1px 3px rgba(0,0,0,.06); cursor: grab; border-left: 3px solid var(--primaria); }
.kanban-card:active { cursor: grabbing; }
.kanban-card.arrastando { opacity: .4; }
.kanban-card-top { display: flex; justify-content: space-between; align-items: center; margin-bottom: .4rem; }
.kanban-card-id { font-weight: 800; font-size: .9rem; color: var(--primaria); }
.kanban-card-tempo { font-size: .7rem; color: var(--texto-sec); }
.kanban-card-tempo.velho { color: var(--erro); font-weight: 700; }
.kanban-card-tempo.medio { color: var(--aviso); font-weight: 700; }
.kanban-card-cliente { font-size: .85rem; font-weight: 600; margin-bottom: .25rem; }
.kanban-card-valor { font-size: .85rem; color: var(--secundaria); font-weight: 700; }
.kanban-card-itens { font-size: .75rem; color: var(--texto-sec); margin-top: .3rem; line-height: 1.4; }

.modal-overlay { position: fixed; inset: 0; background: rgba(0,0,0,.5); z-index: 100; display: flex; align-items: center; justify-content: center; padding: 1rem; overflow-y: auto; }
.modal-admin { background: white; border-radius: 16px; padding: 1.75rem; max-width: 560px; width: 100%; position: relative; }
.modal-admin h2 { font-family: Fraunces, serif; font-size: 1.4rem; margin-bottom: 1.25rem; }
.btn-fechar { position: absolute; top: 1rem; right: 1rem; width: 32px; height: 32px; border-radius: 50%; background: var(--fundo); font-weight: 700; z-index: 2; }
.btn-fechar:hover { background: var(--borda); }

.form-admin { display: flex; flex-direction: column; gap: .9rem; }
.form-admin label { display: flex; flex-direction: column; gap: .3rem; font-size: .85rem; font-weight: 600; color: var(--texto); }
.form-admin input, .form-admin textarea, .form-admin select { padding: .65rem .85rem; border-radius: 8px; border: 1px solid var(--borda); font-family: inherit; font-size: .9rem; background: white; }
.form-admin input:focus, .form-admin textarea:focus, .form-admin select:focus { outline: 2px solid var(--primaria); border-color: transparent; }
.form-admin .row { display: grid; grid-template-columns: 1fr 1fr; gap: .75rem; }
.form-admin .btn-block { width: 100%; margin-top: .5rem; }

.login-body { display: grid; place-items: center; padding: 2rem; background: linear-gradient(135deg, #1F1410, #3A1F15); }
.login-card { background: white; border-radius: 20px; padding: 2.5rem; max-width: 400px; width: 100%; box-shadow: 0 20px 60px rgba(0,0,0,.3); display: flex; flex-direction: column; gap: 1rem; }
.login-logo { font-family: Fraunces, serif; font-weight: 900; font-size: 1.8rem; color: var(--primaria); text-align: center; }
.login-logo span { font-size: .7rem; color: var(--texto-sec); text-transform: uppercase; letter-spacing: .1em; }
.login-card h1 { font-size: 1.1rem; text-align: center; color: var(--texto-sec); font-weight: 500; margin-bottom: .5rem; }
.login-card label { display: flex; flex-direction: column; gap: .3rem; font-size: .85rem; font-weight: 600; }
.login-card input { padding: .75rem 1rem; border-radius: 10px; border: 1px solid var(--borda); font-family: inherit; font-size: .95rem; }
.login-card input:focus { outline: 2px solid var(--primaria); border-color: transparent; }
.login-card .btn-admin-primary { padding: .85rem; border-radius: 10px; font-size: 1rem; font-weight: 700; margin-top: .5rem; }
.login-voltar { text-align: center; font-size: .85rem; }
.login-voltar a { color: var(--primaria); font-weight: 600; }

.toast { position: fixed; bottom: 1.5rem; right: 1.5rem; padding: .85rem 1.25rem; border-radius: 10px; font-weight: 600; color: white; z-index: 200; box-shadow: 0 8px 24px rgba(0,0,0,.2); }
.toast.sucesso { background: var(--sucesso); }
.toast.erro { background: var(--erro); }
.toast.aviso { background: var(--aviso); }

.vazio { text-align: center; padding: 3rem 1rem; color: var(--texto-sec); }

@media (max-width: 900px) {
  .admin-layout { grid-template-columns: 1fr; }
  #sidebar { flex-direction: row; overflow-x: auto; overflow-y: visible; padding: 0; height: auto; position: static; }
  .sidebar-logo { padding: 1rem; border-right: 1px solid rgba(255,255,255,.08); border-bottom: none; flex-shrink: 0; }
  .sidebar-nav { flex-direction: row; padding: 0; flex: 1; }
  .sidebar-nav a { padding: .85rem .9rem; white-space: nowrap; }
  .sidebar-footer { display: flex; align-items: center; gap: .5rem; padding: .5rem .75rem; border-top: none; border-left: 1px solid rgba(255,255,255,.08); }
  .sidebar-user { margin-bottom: 0; font-size: .8rem; }
  .admin-main { padding: 1rem; }
  .kanban { grid-template-columns: repeat(6, 260px); }
  .form-admin .row { grid-template-columns: 1fr; }
}
'@

Write-Host ""
Write-Host "Fix aplicado: 3 arquivos." -ForegroundColor Cyan
Write-Host "  - src/server.js (CSP: libera script-src-attr)" -ForegroundColor Yellow
Write-Host "  - public/js/admin-common.js (fallback event delegation)" -ForegroundColor Yellow
Write-Host "  - public/css/admin.css (sidebar sticky)" -ForegroundColor Yellow