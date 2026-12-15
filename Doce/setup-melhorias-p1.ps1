# setup-melhorias-p1.ps1 - Melhorias Parte 1: senha, footer, 404
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- authController: adicionar trocarSenha ----------
New-File "src/controllers/authController.js" @'
import db from '../config/db.js';
import { hashPassword, verifyPassword } from '../utils/password.js';
import { gerarAccessToken, gerarRefreshToken, verificarRefreshToken, revogarRefreshToken, revogarTodosDoUsuario } from '../utils/jwt.js';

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

// NOVO: trocar senha (cliente ou admin, logado)
export async function trocarSenha(req, res, next) {
  try {
    const { senha_atual, senha_nova } = req.body || {};
    if (!senha_atual || !senha_nova) return res.status(400).json({ erro: 'Senha atual e nova sao obrigatorias' });
    if (senha_nova.length < 8) return res.status(400).json({ erro: 'Nova senha deve ter no minimo 8 caracteres' });
    if (senha_atual === senha_nova) return res.status(400).json({ erro: 'Nova senha deve ser diferente da atual' });

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });

    const ok = await verifyPassword(senha_atual, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Senha atual incorreta' });

    const novoHash = await hashPassword(senha_nova);
    db.prepare('UPDATE users SET senha_hash = ? WHERE id = ?').run(novoHash, user.id);
    // Revoga todos os refresh tokens (forca re-login em outros dispositivos)
    revogarTodosDoUsuario(user.id);
    return res.json({ ok: true, mensagem: 'Senha alterada. Faca login novamente.' });
  } catch (err) { next(err); }
}
'@

# ---------- routes/auth: adicionar PATCH /senha ----------
New-File "src/routes/auth.js" @'
import { Router } from 'express';
import { registrar, login, refresh, logout, me, trocarSenha } from '../controllers/authController.js';
import { autenticar } from '../middleware/auth.js';
import { authLimiter } from '../middleware/rateLimit.js';

const router = Router();
router.post('/register', authLimiter, registrar);
router.post('/login', authLimiter, login);
router.post('/refresh', refresh);
router.post('/logout', logout);
router.get('/me', autenticar, me);
router.patch('/senha', autenticar, trocarSenha);

export default router;
'@

# ---------- admin-common: link "Conta" na sidebar ----------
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
    { href: '/admin/cozinha.html', label: 'Modo cozinha', icon: 'K', key: 'cozinha' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' },
    { href: '/admin/conta.html', label: 'Minha conta', icon: 'A', key: 'conta' }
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

# ---------- admin/conta.html ----------
New-File "public/admin/conta.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Minha conta - Doce Gula Admin</title>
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
        <div><h1>Minha conta</h1><p class="subtitulo">Gerencie seu perfil e senha</p></div>
      </div>

      <div style="max-width:520px">
        <div class="chart-card" style="margin-bottom:1.5rem">
          <h2>Dados do perfil</h2>
          <div id="perfil-info" style="margin-top:1rem"></div>
        </div>

        <div class="chart-card">
          <h2>Alterar senha</h2>
          <p style="font-size:.9rem;color:#6E6E73;margin-bottom:1rem">Recomendado trocar a senha padrao antes de colocar em producao. Use no minimo 8 caracteres.</p>
          <form class="form-admin" id="form-senha">
            <label>Senha atual <input type="password" id="senha-atual" required autocomplete="current-password"></label>
            <label>Nova senha <input type="password" id="senha-nova" required minlength="8" autocomplete="new-password"></label>
            <label>Confirmar nova senha <input type="password" id="senha-conf" required minlength="8" autocomplete="new-password"></label>
            <button type="submit" class="btn-admin btn-admin-primary btn-block">Alterar senha</button>
          </form>
        </div>
      </div>
    </main>
  </div>

  <div id="toast" class="toast hidden"></div>
  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-conta.js"></script>
</body>
</html>
'@

New-File "public/js/admin-conta.js" @'
document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('conta');

  const user = getUsuario();
  document.getElementById('perfil-info').innerHTML =
    '<p style="margin-bottom:.5rem"><strong>Nome:</strong> ' + user.nome + '</p>' +
    '<p style="margin-bottom:.5rem"><strong>Email:</strong> ' + user.email + '</p>' +
    '<p><strong>Tipo:</strong> ' + (user.role === 'admin' ? 'Administrador' : 'Cliente') + '</p>';

  document.getElementById('form-senha').addEventListener('submit', async (e) => {
    e.preventDefault();
    const atual = document.getElementById('senha-atual').value;
    const nova = document.getElementById('senha-nova').value;
    const conf = document.getElementById('senha-conf').value;

    if (nova !== conf) return toast('Nova senha e confirmacao nao coincidem', 'erro');
    if (nova.length < 8) return toast('Nova senha deve ter no minimo 8 caracteres', 'erro');
    if (atual === nova) return toast('Nova senha deve ser diferente da atual', 'erro');

    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Alterando...';
    try {
      await adminFetch('/auth/senha', { method: 'PATCH', body: { senha_atual: atual, senha_nova: nova } });
      toast('Senha alterada! Faca login novamente.');
      setTimeout(() => { logout(); }, 1500);
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Alterar senha';
    }
  });
});
'@

# ---------- 404.html ----------
New-File "public/404.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Pagina nao encontrada - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <style>
    .nf-main { min-height: 80vh; display: grid; place-items: center; text-align: center; padding: 2rem; }
    .nf-numero { font-family: Fraunces, serif; font-size: clamp(6rem, 20vw, 12rem); font-weight: 900; color: var(--primaria); line-height: 1; letter-spacing: -.03em; }
    .nf-titulo { font-family: Fraunces, serif; font-size: 1.75rem; margin: .5rem 0 1rem; color: var(--texto); }
    .nf-texto { color: var(--texto-secundario); max-width: 400px; margin: 0 auto 2rem; }
    .nf-acoes { display: flex; gap: .75rem; justify-content: center; flex-wrap: wrap; }
  </style>
</head>
<body>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <a href="/" class="btn btn-ghost">Voltar</a>
    </div>
  </header>
  <main class="nf-main">
    <div>
      <div class="nf-numero">404</div>
      <h1 class="nf-titulo">Essa pagina fugiu da cozinha</h1>
      <p class="nf-texto">O link que voce tentou acessar nao existe ou foi removido. Mas o cardapio continua quentinho.</p>
      <div class="nf-acoes">
        <a href="/" class="btn btn-primario">Ver cardapio</a>
        <a href="/conta.html" class="btn btn-secundario">Minha conta</a>
      </div>
    </div>
  </main>
</body>
</html>
'@

# ---------- Footer comum (HTML) ----------
# Vou criar um CSS + um JS que injeta o footer automaticamente pra nao ter que reescrever tudo
New-File "public/css/footer.css" @'
.site-footer {
  background: #2E1A16;
  color: #FFF7EF;
  padding: 3rem 0 1.5rem;
  margin-top: 4rem;
}
.site-footer .container { max-width: 1200px; margin: 0 auto; padding: 0 1.25rem; }
.footer-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
  gap: 2rem;
  margin-bottom: 2rem;
}
.footer-col h3 {
  font-family: Fraunces, serif;
  font-size: 1.2rem;
  color: #FFC43D;
  margin-bottom: .75rem;
  font-weight: 900;
}
.footer-col p, .footer-col a {
  color: rgba(255,247,239,.75);
  font-size: .9rem;
  line-height: 1.7;
  text-decoration: none;
  display: block;
}
.footer-col a:hover { color: #FFC43D; }
.footer-col .footer-social { display: flex; gap: .75rem; margin-top: .5rem; }
.footer-col .footer-social a {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 36px; height: 36px;
  border-radius: 50%;
  background: rgba(255,255,255,.08);
  font-size: 1rem;
}
.footer-col .footer-social a:hover { background: #C9184A; color: white; }
.footer-bottom {
  border-top: 1px solid rgba(255,255,255,.1);
  padding-top: 1.25rem;
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
  flex-wrap: wrap;
  font-size: .8rem;
  color: rgba(255,247,239,.5);
}
.footer-bottom .footer-admin { color: rgba(255,247,239,.35); font-size: .75rem; text-decoration: none; }
.footer-bottom .footer-admin:hover { color: rgba(255,247,239,.7); }
'@

New-File "public/js/footer.js" @'
// Injeta footer padrao em qualquer pagina do cliente que tenha <body data-with-footer>
(function() {
  document.addEventListener('DOMContentLoaded', () => {
    if (!document.body.hasAttribute('data-with-footer')) return;
    const footer = document.createElement('footer');
    footer.className = 'site-footer';
    footer.innerHTML =
      '<div class="container">' +
      '<div class="footer-grid">' +
      '<div class="footer-col"><h3>Doce Gula</h3><p>Lanches, doces e bebidas artesanais feitos com carinho. Delivery rapido na regiao.</p></div>' +
      '<div class="footer-col"><h3>Horario</h3><p>Seg a Sex: 18h as 23h30<br>Sab e Dom: 12h as 23h30</p></div>' +
      '<div class="footer-col"><h3>Contato</h3><p>Rua Exemplo, 123 - Centro<br>Sao Paulo - SP</p><a href="https://wa.me/5511999999999" target="_blank" rel="noopener">WhatsApp: (11) 99999-9999</a></div>' +
      '<div class="footer-col"><h3>Redes</h3><div class="footer-social"><a href="https://instagram.com/docegula" target="_blank" rel="noopener" aria-label="Instagram">IG</a><a href="https://wa.me/5511999999999" target="_blank" rel="noopener" aria-label="WhatsApp">WA</a></div><p style="margin-top:.75rem">Pix &middot; Dinheiro &middot; Cartao na entrega</p></div>' +
      '</div>' +
      '<div class="footer-bottom"><span>&copy; ' + new Date().getFullYear() + ' Doce Gula &middot; Feito com carinho</span><a href="/admin/login.html" class="footer-admin">Area do administrador</a></div>' +
      '</div>';
    document.body.appendChild(footer);
  });
})();
'@

# ---------- index.html com footer + scripts ----------
New-File "public/index.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Doce Gula - Lanches e Doces Artesanais | Delivery</title>
  <meta name="description" content="Bateu a gula? A gente resolve. Lanches artesanais, doces e bebidas com entrega rapida. Peca online na Doce Gula.">
  <meta name="theme-color" content="#C9184A">
  <meta name="robots" content="index, follow">
  <meta property="og:title" content="Doce Gula - Lanches e Doces Artesanais">
  <meta property="og:description" content="Bateu a gula? A gente resolve. Peca online.">
  <meta property="og:type" content="website">
  <meta property="og:image" content="/icons/icon.svg">
  <meta property="og:url" content="https://docegula.com.br/">
  <link rel="manifest" href="/manifest.json">
  <link rel="icon" type="image/svg+xml" href="/icons/icon.svg">
  <link rel="apple-touch-icon" href="/icons/icon.svg">
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/extra.css">
  <link rel="stylesheet" href="/css/footer.css">
  <script type="application/ld+json">
  {"@context":"https://schema.org","@type":"Restaurant","name":"Doce Gula","description":"Lanches artesanais, doces e bebidas. Delivery rapido.","servesCuisine":["Lanches","Doces","Bebidas"],"priceRange":"$$","image":"/icons/icon.svg","url":"https://docegula.com.br","telephone":"+55-11-99999-9999","address":{"@type":"PostalAddress","streetAddress":"Rua Exemplo, 123","addressLocality":"Sao Paulo","addressRegion":"SP","postalCode":"01000-000","addressCountry":"BR"},"acceptsReservations":"False"}
  </script>
</head>
<body data-with-footer>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo" aria-label="Doce Gula - Inicio">Doce Gula</a>
      <nav class="header-nav" aria-label="Menu principal">
        <a href="/conta.html" id="link-conta" class="btn btn-ghost hidden">Minha conta</a>
        <span id="usuario-nome" class="usuario-nome"></span>
        <button id="btn-login" class="btn btn-ghost" type="button">Entrar</button>
        <button id="btn-carrinho" class="btn btn-carrinho" type="button" aria-label="Abrir carrinho">Carrinho <span id="carrinho-contador" class="contador hidden">0</span></button>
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
        <label for="busca" style="position:absolute;left:-9999px">Buscar produto</label>
        <input type="text" id="busca" placeholder="Buscar produto..." class="input-busca" aria-label="Buscar produto">
      </div>
      <div id="categorias" class="categorias-pills" role="group" aria-label="Filtrar por categoria"></div>
      <div id="produtos" class="produtos-grid" aria-live="polite"><p class="loading">Carregando produtos...</p></div>
    </div>
  </section>

  <div id="carrinho-overlay" class="drawer-overlay hidden"></div>
  <aside id="carrinho-drawer" class="drawer hidden" aria-label="Carrinho">
    <header class="drawer-header"><h2>Seu carrinho</h2><button id="fechar-carrinho" class="btn-fechar" type="button" aria-label="Fechar carrinho">X</button></header>
    <div id="carrinho-itens" class="drawer-itens"></div>
    <footer class="drawer-footer">
      <div class="total-linha"><span>Total</span><strong id="carrinho-total">R$ 0,00</strong></div>
      <button id="btn-finalizar" class="btn btn-primario btn-block" type="button">Finalizar pedido</button>
    </footer>
  </aside>

  <div id="login-modal" class="modal-overlay hidden">
    <div class="modal">
      <button id="fechar-login" class="btn-fechar modal-fechar" type="button" aria-label="Fechar">X</button>
      <h2 id="login-titulo">Entrar</h2>
      <form id="form-login" class="form">
        <label>Email <input type="email" id="login-email" required autocomplete="email"></label>
        <label>Senha <input type="password" id="login-senha" required autocomplete="current-password"></label>
        <button type="submit" class="btn btn-primario btn-block">Entrar</button>
      </form>
      <form id="form-cadastro" class="form hidden">
        <label>Nome <input type="text" id="cad-nome" required autocomplete="name"></label>
        <label>Email <input type="email" id="cad-email" required autocomplete="email"></label>
        <label>Telefone <input type="tel" id="cad-telefone" autocomplete="tel"></label>
        <label>Senha <input type="password" id="cad-senha" required minlength="6" autocomplete="new-password"></label>
        <button type="submit" class="btn btn-primario btn-block">Cadastrar</button>
      </form>
      <p class="login-toggle"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a></p>
    </div>
  </div>

  <div id="pwa-banner" class="pwa-banner hidden">
    <strong>Instalar Doce Gula</strong>
    <span style="font-size:.85rem;opacity:.9">Adicione a tela inicial e peca mais rapido.</span>
    <div class="actions">
      <button class="btn-instalar" onclick="instalarPWA()">Instalar</button>
      <button class="btn-depois" onclick="document.getElementById('pwa-banner').classList.add('hidden')">Agora nao</button>
    </div>
  </div>

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/app.js"></script>
  <script src="/js/a11y.js"></script>
  <script src="/js/whatsapp.js"></script>
  <script src="/js/pwa.js"></script>
  <script src="/js/footer.js"></script>
</body>
</html>
'@

# ---------- Adicionar data-with-footer + footer.css + footer.js nas paginas ----------
$paginas = @('public/checkout.html', 'public/conta.html', 'public/pedido.html')
foreach ($pag in $paginas) {
    $path = Join-Path (Get-Location) $pag
    if (Test-Path $path) {
        $content = Get-Content $path -Raw
        # adiciona data-with-footer no body se nao tiver
        if ($content -notmatch 'data-with-footer') {
            $content = $content -replace '<body>', '<body data-with-footer>'
        }
        # adiciona footer.css se nao tiver
        if ($content -notmatch 'footer\.css') {
            $content = $content -replace '</head>', '  <link rel="stylesheet" href="/css/footer.css">
</head>'
        }
        # adiciona footer.js antes do </body>
        if ($content -notmatch 'footer\.js') {
            $content = $content -replace '</body>', '  <script src="/js/footer.js"></script>
</body>'
        }
        [System.IO.File]::WriteAllText($path, $content, $utf8)
        Write-Host "OK  $pag (footer injetado)" -ForegroundColor Green
    }
}

# ---------- server.js: rota 404 (fallback) ----------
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

// 404 para paginas nao encontradas (so GET HTML; /api tem handler proprio)
app.use((req, res, next) => {
  if (req.method === 'GET' && !req.path.startsWith('/api/') && !req.path.includes('.')) {
    return res.status(404).sendFile(join(__dirname, '..', 'public', '404.html'));
  }
  next();
});

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Admin: http://localhost:${PORT}/admin/`);
});
'@

# ---------- README atualizado ----------
New-File "README.md" @'
# Doce Gula

Loja de lanches e doces - site completo com area do cliente e painel administrativo.

## Stack
- Node.js + Express
- SQLite (better-sqlite3)
- JWT + scrypt + refresh token
- Helmet + rate limit
- Chart.js (dashboard admin)

## Como rodar
 npm install
npm run seed:admin
npm run dev


Acesse: http://localhost:3000
Admin: http://localhost:3000/admin/login.html

## ANTES DE COLOCAR EM PRODUCAO

### 1. Trocar a senha do admin
Faca login como admin, va em "Minha conta" no painel e altere a senha.
A senha padrao e `admin123` e NAO deve ir pra producao.

### 2. Gerar JWT_SECRET novo
Rode no terminal:
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"

Cole o resultado no `.env` do servidor de producao em `JWT_SECRET`.
Nunca commite o `.env` no git.

### 3. Configurar variaveis de ambiente na hospedagem
- `NODE_ENV=production`
- `JWT_SECRET=<novo secret>`
- `PORT=3000`
- `DB_PATH=./database/docegula.db`
- `TAXA_ENTREGA=5`

### 4. Configurar WhatsApp e Pix reais
- `public/js/whatsapp.js`: trocar `5511999999999` pelo numero da loja
- `public/js/checkout.js`: configurar chave Pix (quando integrar gateway)

## Scripts
- `npm run dev` - servidor com auto-reload
- `npm start` - producao
- `npm run db:reset` - apaga o banco (sera recriado ao subir)
- `npm run seed:admin` - cria o admin padrao
- `npm test` - testes automatizados (Playwright)
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Melhorias Parte 1 aplicadas!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Endpoint PATCH /api/auth/senha (trocar senha)" -ForegroundColor White
Write-Host "  2. Pagina /admin/conta.html (alterar senha + perfil)" -ForegroundColor White
Write-Host "  3. Link 'Minha conta' na sidebar do admin" -ForegroundColor White
Write-Host "  4. Footer completo nas paginas do cliente" -ForegroundColor White
Write-Host "  5. Link discreto 'Area do administrador' no footer" -ForegroundColor White
Write-Host "  6. Pagina 404 bonita" -ForegroundColor White
Write-Host "  7. README com instrucoes de producao" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra http://localhost:3000/admin/conta.html e troque a senha" -ForegroundColor Yellow
Write-Host "  3) Abra http://localhost:3000/qualquercoisa e veja o 404" -ForegroundColor Yellow