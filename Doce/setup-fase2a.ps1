# setup-fase2a.ps1 v2 - Fase 2A: skeleton + empty + confetti + modal + mais-pedidos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

# === 1. Backend: mais-pedidos ===
Write-Host ""
Write-Host "=== 1. Backend: endpoint mais-pedidos ===" -ForegroundColor Cyan

$pcPath = "src\controllers\productController.js"
$pc = Read-File $pcPath
if (-not $pc.Contains('maisPedidos')) {
    $novoMetodo = @'

export function maisPedidos(req, res) {
  const limit = Math.min(Number(req.query.limit) || 6, 20);
  const rows = db.prepare(
    "SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, " +
    "p.categoria_id, c.nome AS categoria_nome, SUM(oi.quantidade) as total_vendido " +
    "FROM products p " +
    "INNER JOIN order_items oi ON oi.produto_id = p.id " +
    "INNER JOIN orders o ON o.id = oi.pedido_id AND o.status <> 'CANCELADO' " +
    "LEFT JOIN categories c ON c.id = p.categoria_id " +
    "WHERE p.ativo = 1 " +
    "GROUP BY p.id " +
    "ORDER BY total_vendido DESC " +
    "LIMIT ?"
  ).all(limit);
  res.json({ produtos: rows });
}
'@
    $pc = $pc + $novoMetodo
    Write-File $pcPath $pc
    Write-Host "  OK  maisPedidos adicionado" -ForegroundColor Green
}

$prPath = "src\routes\products.js"
$pr = Read-File $prPath
if (-not $pr.Contains("mais-pedidos")) {
    $pr = $pr.Replace(
        "listarAtivos, listarTodos, buscarPorId, criar, atualizar, deletar, toggleAtivo, ajustarEstoque",
        "listarAtivos, listarTodos, buscarPorId, criar, atualizar, deletar, toggleAtivo, ajustarEstoque, maisPedidos"
    )
    $pr = $pr.Replace(
        "router.get('/', listarAtivos);",
        "router.get('/', listarAtivos);`nrouter.get('/mais-pedidos', maisPedidos);"
    )
    Write-File $prPath $pr
    Write-Host "  OK  rota /api/produtos/mais-pedidos" -ForegroundColor Green
}

# === 2. CSS ui-extras ===
Write-Host ""
Write-Host "=== 2. CSS: skeleton + empty + modal ===" -ForegroundColor Cyan

New-File "public/css/ui-extras.css" @'

/* === SKELETON LOADERS === */
@keyframes shimmer {
  0% { background-position: 200% 0; }
  100% { background-position: -200% 0; }
}
.skeleton-line {
  background: linear-gradient(90deg, #f0ece8 0%, #e4ded8 50%, #f0ece8 100%);
  background-size: 200% 100%;
  animation: shimmer 1.5s infinite;
  border-radius: 6px;
  height: 14px;
}
.skeleton-card {
  background: white;
  border-radius: 16px;
  overflow: hidden;
  box-shadow: 0 4px 16px rgba(46,26,22,0.08);
  pointer-events: none;
}
.skeleton-img {
  aspect-ratio: 4/3;
  background: linear-gradient(90deg, #f0ece8 0%, #e4ded8 50%, #f0ece8 100%);
  background-size: 200% 100%;
  animation: shimmer 1.5s infinite;
}
.skeleton-body { padding: 1rem; }
.skeleton-body .skeleton-line { margin-bottom: .6rem; }
.skeleton-body .skeleton-line.title { height: 18px; width: 70%; }
.skeleton-body .skeleton-line.desc { height: 12px; width: 100%; }
.skeleton-body .skeleton-line.desc.short { width: 60%; }
.skeleton-footer { display: flex; justify-content: space-between; align-items: center; margin-top: .75rem; }
.skeleton-body .skeleton-line.price { height: 20px; width: 40%; }
.skeleton-body .skeleton-line.btn { height: 32px; width: 35%; border-radius: 999px; }

.skeleton-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 1rem 1.25rem;
  background: white;
  border-radius: 14px;
  margin-bottom: .75rem;
  box-shadow: 0 1px 3px rgba(0,0,0,.05);
}
.skeleton-row .skeleton-line { flex: 1; margin-right: .75rem; }
.skeleton-row .skeleton-line:last-child { flex: 0 0 80px; margin-right: 0; }

/* === EMPTY STATES === */
.empty-state {
  text-align: center;
  padding: 2.5rem 1rem;
  grid-column: 1 / -1;
}
.empty-svg {
  width: 100px;
  height: 100px;
  margin: 0 auto 1rem;
  display: block;
}
.empty-title {
  font-family: Fraunces, serif;
  font-size: 1.35rem;
  color: #2E1A16;
  margin-bottom: .4rem;
  font-weight: 900;
}
.empty-desc {
  color: #8A6F68;
  font-size: .95rem;
  margin-bottom: 1.25rem;
  max-width: 320px;
  margin-left: auto;
  margin-right: auto;
}

/* === MODAL DE PRODUTO === */
.produto-modal {
  padding: 0 !important;
  overflow: hidden;
  max-width: 480px !important;
}
.produto-modal .modal-fechar {
  z-index: 2;
  background: rgba(255,255,255,.95) !important;
  box-shadow: 0 2px 8px rgba(0,0,0,.15);
}
.pm-img {
  aspect-ratio: 16/10;
  background: linear-gradient(135deg, #FFE4C4, #FFC9D9);
  background-size: cover;
  background-position: center;
  display: flex;
  align-items: center;
  justify-content: center;
}
.pm-img .produto-img-placeholder {
  font-family: Fraunces, serif;
  font-size: 4rem;
  font-weight: 900;
  color: #C9184A;
  opacity: .5;
}
.pm-body { padding: 1.5rem; }
.pm-body h2 {
  font-family: Fraunces, serif;
  font-size: 1.5rem;
  color: #2E1A16;
  margin-bottom: .5rem;
}
.pm-desc {
  color: #8A6F68;
  font-size: .95rem;
  line-height: 1.5;
  margin-bottom: 1.25rem;
}
.pm-preco {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1.25rem;
}
.pm-preco strong {
  font-size: 1.5rem;
  color: #E8892F;
  font-family: Fraunces, serif;
}
.pm-esgotado {
  background: #F5E5E5;
  color: #D64545;
  padding: .25rem .75rem;
  border-radius: 999px;
  font-size: .75rem;
  font-weight: 700;
  text-transform: uppercase;
}
.pm-qtd-wrap {
  display: flex;
  align-items: center;
  gap: 1rem;
  margin-bottom: 1.25rem;
  justify-content: center;
}
.pm-qtd-wrap label {
  font-size: .85rem;
  color: #8A6F68;
  font-weight: 600;
}
.pm-qtd-ctrl {
  display: inline-flex;
  align-items: center;
  gap: .5rem;
  background: #FFF7EF;
  border-radius: 999px;
  padding: .3rem;
}
.pm-qtd-ctrl button {
  width: 36px;
  height: 36px;
  border-radius: 50%;
  background: white;
  font-weight: 700;
  font-size: 1.1rem;
  color: #C9184A;
  border: none;
  cursor: pointer;
}
.pm-qtd-ctrl button:disabled { opacity: .4; cursor: not-allowed; }
.pm-qtd-ctrl span {
  min-width: 32px;
  text-align: center;
  font-weight: 700;
  font-size: 1rem;
}

/* === MAIS PEDIDOS === */
.mais-pedidos-section {
  padding: 2.5rem 0 3rem;
  background: linear-gradient(180deg, rgba(255,196,61,.08) 0%, transparent 100%);
}
.mais-pedidos-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
  gap: 1rem;
}
@media (max-width: 640px) {
  .mais-pedidos-grid {
    grid-template-columns: none;
    grid-auto-flow: column;
    grid-auto-columns: 220px;
    overflow-x: auto;
    scroll-snap-type: x mandatory;
    padding-bottom: .5rem;
  }
  .mais-pedidos-grid .produto-card { scroll-snap-align: start; }
}

/* === ANIMACOES === */
@keyframes flyBounce {
  0% { transform: scale(1); }
  50% { transform: scale(1.4); }
  100% { transform: scale(1); }
}
.contador.bounce { animation: flyBounce .4s ease; }

.fade-in { animation: fadeIn .35s ease-out; }
@keyframes fadeIn {
  from { opacity: 0; transform: translateY(8px); }
  to { opacity: 1; transform: translateY(0); }
}
'@

# === 3. JS ui-extras ===
Write-Host ""
Write-Host "=== 3. JS: ui-extras ===" -ForegroundColor Cyan

New-File "public/js/ui-extras.js" @'

function renderSkeletonCards(n) {
  n = n || 6;
  let html = '';
  for (let i = 0; i < n; i++) {
    html += '<div class="skeleton-card">' +
      '<div class="skeleton-img"></div>' +
      '<div class="skeleton-body">' +
      '<div class="skeleton-line title"></div>' +
      '<div class="skeleton-line desc"></div>' +
      '<div class="skeleton-line desc short"></div>' +
      '<div class="skeleton-footer">' +
      '<div class="skeleton-line price"></div>' +
      '<div class="skeleton-line btn"></div>' +
      '</div></div></div>';
  }
  return html;
}

function renderSkeletonRows(n) {
  n = n || 3;
  let html = '';
  for (let i = 0; i < n; i++) {
    html += '<div class="skeleton-row"><div class="skeleton-line"></div><div class="skeleton-line"></div><div class="skeleton-line"></div></div>';
  }
  return html;
}

const EMPTY_SVGS = {
  carrinho: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><path d="M30 45 h40 l-5 15 h-30 z" fill="none" stroke="#C9184A" stroke-width="2.5" stroke-linejoin="round"/><circle cx="38" cy="67" r="3" fill="#C9184A"/><circle cx="62" cy="67" r="3" fill="#C9184A"/></svg>',
  pedidos: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><rect x="35" y="28" width="30" height="44" rx="3" fill="none" stroke="#C9184A" stroke-width="2.5"/><path d="M42 40 h16 M42 50 h16 M42 60 h10" stroke="#C9184A" stroke-width="2" stroke-linecap="round"/></svg>',
  busca: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><circle cx="45" cy="45" r="15" fill="none" stroke="#C9184A" stroke-width="2.5"/><path d="M55 55 L65 65" stroke="#C9184A" stroke-width="2.5" stroke-linecap="round"/></svg>'
};

function renderEmptyState(tipo, opts) {
  opts = opts || {};
  const svg = EMPTY_SVGS[tipo] || EMPTY_SVGS.busca;
  const titulo = opts.titulo || 'Nada por aqui';
  const desc = opts.desc || '';
  const cta = opts.cta || '';
  return '<div class="empty-state">' + svg +
    '<p class="empty-title">' + titulo + '</p>' +
    (desc ? '<p class="empty-desc">' + desc + '</p>' : '') +
    cta + '</div>';
}

const produtosCache = {};
function cacheProdutos(lista) {
  if (!Array.isArray(lista)) return;
  for (const p of lista) produtosCache[p.id] = p;
}

function renderProdutoCard(p) {
  const img = p.imagem_url ? 'style="background-image:url(\'' + p.imagem_url + '\')"' : '';
  const placeholder = p.imagem_url ? '' : '<span class="produto-img-placeholder">DG</span>';
  const btn = p.estoque > 0
    ? '<button class="btn btn-primario btn-sm" data-add="' + p.id + '" type="button">+ Adicionar</button>'
    : '<span class="esgotado">Esgotado</span>';
  return '<div class="produto-card" data-produto-id="' + p.id + '">' +
    '<div class="produto-img" ' + img + '>' + placeholder + '</div>' +
    '<div class="produto-body">' +
    '<h3>' + p.nome + '</h3>' +
    '<p class="produto-desc">' + (p.descricao || '') + '</p>' +
    '<div class="produto-footer">' +
    '<strong class="produto-preco">R$ ' + Number(p.preco).toFixed(2).replace('.', ',') + '</strong>' +
    btn + '</div></div></div>';
}

function bindProdutoCards(container) {
  if (!container) return;
  container.onclick = function(e) {
    const addBtn = e.target.closest('[data-add]');
    if (addBtn) {
      e.stopPropagation();
      const id = Number(addBtn.dataset.add);
      const prod = produtosCache[id];
      if (!prod) return;
      const card = addBtn.closest('.produto-card');
      const img = card ? card.querySelector('.produto-img') : null;
      if (typeof flyToCartFrom === 'function') flyToCartFrom(img, prod.imagem_url);
      if (typeof carrinho !== 'undefined' && typeof toast === 'function') {
        carrinho.adicionar(prod);
        toast(prod.nome + ' adicionado!');
        bounceCounter();
      }
      return;
    }
    const card = e.target.closest('.produto-card');
    if (card) {
      const id = Number(card.dataset.produtoId);
      const prod = produtosCache[id];
      if (prod) abrirProdutoModal(prod);
    }
  };
}

let _pmProduto = null;
let _pmQtd = 1;

function abrirProdutoModal(produto) {
  _pmProduto = produto;
  _pmQtd = 1;
  const modal = document.getElementById('produto-modal');
  if (!modal) return;
  document.getElementById('pm-nome').textContent = produto.nome;
  document.getElementById('pm-desc').textContent = produto.descricao || 'Sem descricao disponivel.';
  document.getElementById('pm-preco-valor').textContent = 'R$ ' + Number(produto.preco).toFixed(2).replace('.', ',');
  document.getElementById('pm-qtd-valor').textContent = '1';
  const imgDiv = document.getElementById('pm-img');
  if (produto.imagem_url) {
    imgDiv.style.backgroundImage = 'url(' + produto.imagem_url + ')';
    imgDiv.innerHTML = '';
  } else {
    imgDiv.style.backgroundImage = '';
    imgDiv.innerHTML = '<span class="produto-img-placeholder">DG</span>';
  }
  const esgotado = document.getElementById('pm-esgotado');
  const btnAdd = document.getElementById('pm-btn-add');
  if (produto.estoque === 0) {
    esgotado.classList.remove('hidden');
    btnAdd.disabled = true;
    btnAdd.textContent = 'Esgotado';
  } else {
    esgotado.classList.add('hidden');
    btnAdd.disabled = false;
    btnAdd.textContent = 'Adicionar ao carrinho';
  }
  modal.classList.remove('hidden');
}

function fecharProdutoModal() {
  const modal = document.getElementById('produto-modal');
  if (modal) modal.classList.add('hidden');
  _pmProduto = null;
  _pmQtd = 1;
}

function pmAumentar() {
  if (!_pmProduto) return;
  if (_pmQtd < _pmProduto.estoque) {
    _pmQtd++;
    document.getElementById('pm-qtd-valor').textContent = _pmQtd;
  }
}

function pmDiminuir() {
  if (_pmQtd > 1) {
    _pmQtd--;
    document.getElementById('pm-qtd-valor').textContent = _pmQtd;
  }
}

function pmAdicionar() {
  if (!_pmProduto) return;
  const qtd = _pmQtd;
  const prod = _pmProduto;
  carrinho.adicionar(prod, qtd);
  toast(prod.nome + ' x' + qtd + ' adicionado!');
  bounceCounter();
  fecharProdutoModal();
}

function flyToCartFrom(sourceEl, imgUrl) {
  if (window.innerWidth < 640) return;
  const cart = document.getElementById('btn-carrinho');
  if (!cart || !sourceEl) return;
  const rect = sourceEl.getBoundingClientRect();
  const cartRect = cart.getBoundingClientRect();
  const fly = document.createElement('div');
  fly.style.cssText = 'position:fixed;left:' + rect.left + 'px;top:' + rect.top + 'px;width:' + rect.width + 'px;height:' + rect.height + 'px;background:' + (imgUrl ? 'url(' + imgUrl + ') center/cover' : 'linear-gradient(135deg,#FFE4C4,#FFC9D9)') + ';border-radius:12px;z-index:9999;pointer-events:none;transition:all .65s cubic-bezier(.4,0,.2,1);box-shadow:0 4px 16px rgba(0,0,0,.2)';
  document.body.appendChild(fly);
  requestAnimationFrame(function() {
    fly.style.left = (cartRect.left + cartRect.width / 2 - 10) + 'px';
    fly.style.top = (cartRect.top + cartRect.height / 2 - 10) + 'px';
    fly.style.width = '20px';
    fly.style.height = '20px';
    fly.style.opacity = '0';
    fly.style.borderRadius = '50%';
  });
  setTimeout(function() { fly.remove(); }, 700);
}

function bounceCounter() {
  const c = document.getElementById('carrinho-contador');
  if (!c) return;
  c.classList.remove('bounce');
  void c.offsetWidth;
  c.classList.add('bounce');
  setTimeout(function() { c.classList.remove('bounce'); }, 450);
}

function dispararConfetti() {
  if (typeof confetti === 'undefined') return false;
  confetti({
    particleCount: 100,
    spread: 70,
    origin: { y: 0.6 },
    colors: ['#C9184A', '#E8892F', '#FFC43D', '#FFF7EF']
  });
  return true;
}

window.renderSkeletonCards = renderSkeletonCards;
window.renderSkeletonRows = renderSkeletonRows;
window.renderEmptyState = renderEmptyState;
window.cacheProdutos = cacheProdutos;
window.renderProdutoCard = renderProdutoCard;
window.bindProdutoCards = bindProdutoCards;
window.abrirProdutoModal = abrirProdutoModal;
window.fecharProdutoModal = fecharProdutoModal;
window.pmAumentar = pmAumentar;
window.pmDiminuir = pmDiminuir;
window.pmAdicionar = pmAdicionar;
window.flyToCartFrom = flyToCartFrom;
window.bounceCounter = bounceCounter;
window.dispararConfetti = dispararConfetti;
'@

# === 4. app.js ===
Write-Host ""
Write-Host "=== 4. app.js ===" -ForegroundColor Cyan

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
  el.innerHTML = '<button class="pill ' + (categoriaAtiva === null ? 'active' : '') + '" data-cat="" type="button">Todas</button>' +
    categoriasCache.map(c => '<button class="pill ' + (categoriaAtiva === c.id ? 'active' : '') + '" data-cat="' + c.id + '" type="button">' + c.nome + '</button>').join('');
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
  container.innerHTML = renderSkeletonCards(6);
  try {
    let qs = '?';
    if (categoriaAtiva) qs += 'categoria_id=' + categoriaAtiva + '&';
    if (buscaAtual) qs += 'busca=' + encodeURIComponent(buscaAtual);
    const data = await apiFetch('/produtos' + qs);
    if (data.produtos.length === 0) {
      container.innerHTML = renderEmptyState('busca', {
        titulo: buscaAtual ? 'Nenhum resultado' : 'Nenhum produto aqui',
        desc: buscaAtual ? 'Tente buscar por outro termo.' : 'Ainda nao temos produtos nessa categoria.'
      });
      return;
    }
    cacheProdutos(data.produtos);
    container.innerHTML = data.produtos.map(renderProdutoCard).join('');
    container.classList.remove('fade-in');
    void container.offsetWidth;
    container.classList.add('fade-in');
    bindProdutoCards(container);
  } catch (e) {
    container.innerHTML = renderEmptyState('busca', { titulo: 'Erro ao carregar', desc: e.message });
  }
}

async function carregarMaisPedidos() {
  try {
    const data = await apiFetch('/produtos/mais-pedidos?limit=6');
    if (!data.produtos || data.produtos.length === 0) return;
    const section = document.getElementById('mais-pedidos');
    const grid = document.getElementById('mais-pedidos-grid');
    if (!section || !grid) return;
    cacheProdutos(data.produtos);
    grid.innerHTML = data.produtos.map(renderProdutoCard).join('');
    section.classList.remove('hidden');
    bindProdutoCards(grid);
  } catch (e) {}
}

async function mostrarTempoInfo() {
  try {
    const cfg = await getConfig();
    const el = document.getElementById('tempo-info');
    if (!el) return;
    const partes = [];
    if (cfg.tempo_entrega_min) partes.push('Entrega em ~' + cfg.tempo_entrega_min + ' min');
    if (cfg.tempo_retirada_min) partes.push('Retirada em ~' + cfg.tempo_retirada_min + ' min');
    if (partes.length > 0) {
      el.textContent = partes.join(' - ');
      el.classList.remove('hidden');
    }
  } catch {}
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
  mostrarTempoInfo();
  configurarHeader();
  configurarCarrinho();
  configurarLogin();
  carregarMaisPedidos();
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

# === 5. index.html ===
Write-Host ""
Write-Host "=== 5. index.html ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$idx = Read-File $idxPath

if (-not $idx.Contains('ui-extras.css')) {
    $idx = $idx.Replace(
        '<link rel="stylesheet" href="/css/footer.css">',
        '<link rel="stylesheet" href="/css/footer.css">
  <link rel="stylesheet" href="/css/ui-extras.css">'
    )
}

if (-not $idx.Contains('canvas-confetti')) {
    $idx = $idx.Replace(
        '<script src="/js/api.js"></script>',
        '<script src="https://cdn.jsdelivr.net/npm/canvas-confetti@1.9.3/dist/confetti.browser.min.js"></script>
  <script src="/js/api.js"></script>
  <script src="/js/ui-extras.js"></script>'
    )
}

if (-not $idx.Contains('id="mais-pedidos"')) {
    $secaoMais = @'
<section id="mais-pedidos" class="mais-pedidos-section hidden">
    <div class="container">
      <h2 class="section-title">Mais pedidos</h2>
      <div id="mais-pedidos-grid" class="mais-pedidos-grid"></div>
    </div>
  </section>

  <section id="cardapio" class="cardapio-section">
'@
    $idx = $idx.Replace('<section id="cardapio" class="cardapio-section">', $secaoMais)
}

if (-not $idx.Contains('id="produto-modal"')) {
    $modalProd = @'
<div id="produto-modal" class="modal-overlay hidden">
    <div class="modal produto-modal">
      <button class="btn-fechar modal-fechar" onclick="fecharProdutoModal()" type="button" aria-label="Fechar">X</button>
      <div class="pm-img" id="pm-img"></div>
      <div class="pm-body">
        <h2 id="pm-nome"></h2>
        <p class="pm-desc" id="pm-desc"></p>
        <div class="pm-preco">
          <strong id="pm-preco-valor"></strong>
          <span class="pm-esgotado hidden" id="pm-esgotado">Esgotado</span>
        </div>
        <div class="pm-qtd-wrap">
          <label>Quantidade</label>
          <div class="pm-qtd-ctrl">
            <button type="button" onclick="pmDiminuir()">-</button>
            <span id="pm-qtd-valor">1</span>
            <button type="button" onclick="pmAumentar()">+</button>
          </div>
        </div>
        <button class="btn btn-primario btn-block" id="pm-btn-add" onclick="pmAdicionar()" type="button">Adicionar ao carrinho</button>
      </div>
    </div>
  </div>

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>
'@
    $idx = $idx.Replace('<div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>', $modalProd)
}

Write-File $idxPath $idx
Write-Host "  OK  index.html atualizado" -ForegroundColor Green

# === 6. checkout (confetti) ===
Write-Host ""
Write-Host "=== 6. checkout ===" -ForegroundColor Cyan

$coPath = "public\checkout.html"
$co = Read-File $coPath
if (-not $co.Contains('canvas-confetti')) {
    $co = $co.Replace(
        '<script src="/js/api.js"></script>',
        '<script src="https://cdn.jsdelivr.net/npm/canvas-confetti@1.9.3/dist/confetti.browser.min.js"></script>
  <script src="/js/api.js"></script>
  <script src="/js/ui-extras.js"></script>'
    )
    Write-File $coPath $co
    Write-Host "  OK  checkout.html (confetti)" -ForegroundColor Green
}

$coJsPath = "public\js\checkout.js"
$coj = Read-File $coJsPath
if (-not $coj.Contains('dispararConfetti')) {
    $oldLine = "      location.href = '/pedido.html?id=' + data.pedido.id;"
    $newLine = "      if (typeof dispararConfetti === 'function' && dispararConfetti()) { setTimeout(function() { location.href = '/pedido.html?id=' + data.pedido.id; }, 850); } else { location.href = '/pedido.html?id=' + data.pedido.id; }"
    if ($coj.Contains($oldLine)) {
        $coj = $coj.Replace($oldLine, $newLine)
        Write-File $coJsPath $coj
        Write-Host "  OK  checkout.js (confetti)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP checkout.js (padrao nao encontrado)" -ForegroundColor Yellow
    }
}

# === 7. conta.js (skeleton + empty state) ===
Write-Host ""
Write-Host "=== 7. conta.js ===" -ForegroundColor Cyan

$contaJsPath = "public\js\conta.js"
$cj = Read-File $contaJsPath

# 7a. Skeleton no inicio de carregarPedidos
if (-not $cj.Contains('renderSkeletonRows')) {
    $oldStart = "    const data = await apiFetch('/pedidos/meus');`n    const lista = document.getElementById('lista-pedidos');"
    $newStart = "    const lista = document.getElementById('lista-pedidos');`n    if (lista && typeof renderSkeletonRows === 'function') lista.innerHTML = renderSkeletonRows(3);`n    const data = await apiFetch('/pedidos/meus');"
    if ($cj.Contains($oldStart)) {
        $cj = $cj.Replace($oldStart, $newStart)
        Write-Host "  OK  skeleton adicionado" -ForegroundColor Green
    } else {
        # tenta variante sem \n (line endings diferentes)
        $oldStart2 = "    const data = await apiFetch('/pedidos/meus');`r`n    const lista = document.getElementById('lista-pedidos');"
        $newStart2 = "    const lista = document.getElementById('lista-pedidos');`r`n    if (lista && typeof renderSkeletonRows === 'function') lista.innerHTML = renderSkeletonRows(3);`r`n    const data = await apiFetch('/pedidos/meus');"
        if ($cj.Contains($oldStart2)) {
            $cj = $cj.Replace($oldStart2, $newStart2)
            Write-Host "  OK  skeleton adicionado (CRLF)" -ForegroundColor Green
        } else {
            Write-Host "  SKIP skeleton (padrao nao encontrado)" -ForegroundColor Yellow
        }
    }
}

# 7b. Empty state - single-line replace
if ($cj.Contains('pedido-vazio')) {
    $old1 = 'lista.innerHTML = ''<p class="pedido-vazio">Voce ainda nao fez pedidos. <a href="/" style="color:var(--primaria);font-weight:600">Ver cardapio</a></p>'';'
    $new1 = 'if (typeof renderEmptyState === ''function'') { lista.innerHTML = renderEmptyState(''pedidos'', { titulo: ''Nenhum pedido ainda'', desc: ''Quando voce fizer seu primeiro pedido, ele aparece aqui.'', cta: ''<a href="/" class="btn btn-primario">Ver cardapio</a>'' }); } else { lista.innerHTML = ''<p class="pedido-vazio">Voce ainda nao fez pedidos.</p>''; }'
    if ($cj.Contains($old1)) {
        $cj = $cj.Replace($old1, $new1)
        Write-Host "  OK  empty state" -ForegroundColor Green
    } else {
        Write-Host "  SKIP empty state (padrao nao encontrado)" -ForegroundColor Yellow
    }
}

Write-File $contaJsPath $cj

$contaPath = "public\conta.html"
$ch = Read-File $contaPath
if (-not $ch.Contains('ui-extras.css')) {
    $ch = $ch.Replace(
        '<link rel="stylesheet" href="/css/extra.css">',
        '<link rel="stylesheet" href="/css/extra.css">
  <link rel="stylesheet" href="/css/ui-extras.css">'
    )
}
if (-not $ch.Contains('ui-extras.js')) {
    $ch = $ch.Replace(
        '<script src="/js/a11y.js"></script>',
        '<script src="/js/ui-extras.js"></script>
  <script src="/js/a11y.js"></script>'
    )
}
Write-File $contaPath $ch
Write-Host "  OK  conta.html (ui-extras)" -ForegroundColor Green

# === 8. Testes ===
Write-Host ""
Write-Host "=== 8. Testes ===" -ForegroundColor Cyan

New-File "tests/api-fase2a.spec.js" @'
import { test, expect } from '@playwright/test';

test.describe('Mais pedidos (home)', () => {
  test('endpoint publico retorna lista', async ({ request }) => {
    const r = await request.get('/api/produtos/mais-pedidos?limit=6');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.produtos)).toBeTruthy();
  });

  test('limit funciona', async ({ request }) => {
    const r = await request.get('/api/produtos/mais-pedidos?limit=2');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.produtos.length).toBeLessThanOrEqual(2);
  });
});

test.describe('Modal de produto (UI)', () => {
  test('clicar no card abre modal', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card', { timeout: 8000 });
    const card = page.locator('.produto-card').first();
    await card.locator('.produto-img').click();
    await expect(page.locator('#produto-modal')).toBeVisible();
    await expect(page.locator('#pm-nome')).not.toBeEmpty();
  });
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "FASE 2A v2 aplicada!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 75 passed)" -ForegroundColor Yellow
Write-Host "  3) Ctrl+Shift+R no navegador e teste visual" -ForegroundColor Yellow