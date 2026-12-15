# setup-design-a.ps1 - Design Phase A: Home WOW
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$aa = [char]0x00E1  # á
$at = [char]0x00E3  # ã
$cc = [char]0x00E7  # ç
$ea = [char]0x00E9  # é
$ot = [char]0x00F5  # õ
$iA = [char]0x00ED  # í

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

# === 1. Backend: badges ===
Write-Host ""
Write-Host "=== 1. Backend: badges em /produtos ===" -ForegroundColor Cyan

$pcPath = "src\controllers\productController.js"
$pc = Read-File $pcPath

$oldListar = @'
export function listarAtivos(req, res) {
  const { categoria_id, busca } = req.query;
  let sql = `
    SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, p.categoria_id, c.nome AS categoria_nome
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    WHERE p.ativo = 1
  `;
  const params = [];
  if (categoria_id) { sql += ' AND p.categoria_id = ?'; params.push(categoria_id); }
  if (busca) { sql += ' AND (p.nome LIKE ? OR p.descricao LIKE ?)'; const termo = '%' + busca + '%'; params.push(termo, termo); }
  sql += ' ORDER BY p.nome';
  const produtos = db.prepare(sql).all(...params);
  res.json({ produtos });
}
'@
$newListar = @'
export function listarAtivos(req, res) {
  const { categoria_id, busca } = req.query;
  let sql = `
    SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, p.categoria_id, c.nome AS categoria_nome, p.criado_em
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    WHERE p.ativo = 1
  `;
  const params = [];
  if (categoria_id) { sql += ' AND p.categoria_id = ?'; params.push(categoria_id); }
  if (busca) { sql += ' AND (p.nome LIKE ? OR p.descricao LIKE ?)'; const termo = '%' + busca + '%'; params.push(termo, termo); }
  sql += ' ORDER BY p.nome';
  const produtos = db.prepare(sql).all(...params);

  // Badges: top 3 mais vendidos + novos (se <= 5 novos)
  const topIds = db.prepare(
    "SELECT oi.produto_id FROM order_items oi INNER JOIN orders o ON o.id = oi.pedido_id " +
    "WHERE o.status <> 'CANCELADO' AND oi.produto_id IS NOT NULL " +
    "GROUP BY oi.produto_id ORDER BY SUM(oi.quantidade) DESC LIMIT 3"
  ).all().map(r => r.produto_id);
  const now = Date.now();
  const SETE_DIAS = 7 * 24 * 3600 * 1000;
  const novos = produtos.filter(p => p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS);
  const mostrarNovo = novos.length <= 5;

  for (const p of produtos) {
    p.badge_top = topIds.includes(p.id);
    p.badge_novo = mostrarNovo && p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS;
    delete p.criado_em;
  }
  res.json({ produtos });
}
'@

if ($pc.Contains($oldListar)) {
    $pc = $pc.Replace($oldListar, $newListar)
    Write-File $pcPath $pc
    Write-Host "  OK  listarAtivos com badges" -ForegroundColor Green
} else {
    Write-Host "  SKIP listarAtivos (padrao nao bateu - usando fallback regex)" -ForegroundColor Yellow
    $pc = $pc -replace '(?s)export function listarAtivos\(req, res\) \{.*?res\.json\(\{ produtos \}\);\r?\n\}', $newListar
    Write-File $pcPath $pc
    Write-Host "  OK  listarAtivos (via regex)" -ForegroundColor Green
}

# === 2. CSS home-wow ===
Write-Host ""
Write-Host "=== 2. CSS home-wow ===" -ForegroundColor Cyan

New-File "public/css/home-wow.css" @'

/* === HERO SPLIT === */
.hero-section { padding: 3rem 0 4rem; }
.hero-split {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 3rem;
  align-items: center;
}
@media (max-width: 768px) {
  .hero-split { grid-template-columns: 1fr; gap: 2rem; }
}
.hero-text { text-align: left; }
.hero-text h1 {
  font-family: Fraunces, serif;
  font-size: clamp(2rem, 5vw, 4rem);
  font-weight: 900;
  color: var(--primaria);
  line-height: 1.05;
  margin-bottom: 1rem;
}
.hero-text p {
  color: var(--texto-secundario);
  font-size: 1.1rem;
  margin-bottom: 1.5rem;
  max-width: 480px;
}
.hero-ctas { display: flex; gap: 1rem; flex-wrap: wrap; margin-bottom: 1.5rem; }
.btn-lg { padding: 1rem 2rem; font-size: 1.05rem; }
.hero-social-proof {
  display: flex;
  align-items: center;
  gap: .5rem;
  font-size: .9rem;
  color: var(--texto-secundario);
  margin-bottom: 1rem;
}
.hero-stars { color: #FFC43D; letter-spacing: 2px; font-size: 1.1rem; }
.tempo-info { margin-top: 1rem; color: var(--texto-secundario); font-size: .9rem; font-weight: 600; }
.hero-image {
  position: relative;
  aspect-ratio: 1 / 1;
  border-radius: 24px;
  overflow: hidden;
  box-shadow: 0 20px 60px rgba(46, 26, 22, 0.18);
  background: linear-gradient(135deg, #FFE4C4, #FFC9D9);
}
.hero-image img { width: 100%; height: 100%; object-fit: cover; display: block; }
.hero-badge-floating {
  position: absolute;
  bottom: 1.25rem;
  left: 1.25rem;
  background: rgba(255, 255, 255, 0.95);
  backdrop-filter: blur(8px);
  padding: .75rem 1.25rem;
  border-radius: 999px;
  font-weight: 700;
  font-size: .9rem;
  color: var(--texto);
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.12);
  display: flex;
  align-items: center;
  gap: .5rem;
}
@media (max-width: 768px) {
  .hero-text { text-align: center; }
  .hero-text p { margin-left: auto; margin-right: auto; }
  .hero-ctas { justify-content: center; }
  .hero-social-proof { justify-content: center; }
  .hero-image { max-width: 400px; margin: 0 auto; aspect-ratio: 4 / 3; }
  .hero-badge-floating { bottom: .75rem; left: .75rem; padding: .5rem 1rem; font-size: .8rem; }
}

/* === CATEGORIAS VISUAIS === */
.categorias-visuais {
  display: flex;
  gap: 1rem;
  overflow-x: auto;
  padding: .5rem .25rem 1rem;
  margin-bottom: 1.5rem;
  scrollbar-width: thin;
  scroll-behavior: smooth;
}
.categorias-visuais::-webkit-scrollbar { height: 6px; }
.categorias-visuais::-webkit-scrollbar-thumb { background: var(--borda); border-radius: 999px; }
.cat-visual {
  flex-shrink: 0;
  width: 110px;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: .5rem;
  padding: 0;
  background: transparent;
  border: none;
  cursor: pointer;
  transition: transform .15s;
}
.cat-visual:hover { transform: translateY(-3px); }
.cat-visual.active .cat-visual-img {
  border-color: var(--primaria);
  box-shadow: 0 4px 16px rgba(201, 24, 74, 0.35);
}
.cat-visual.active .cat-visual-nome { color: var(--primaria); font-weight: 700; }
.cat-visual-img {
  width: 96px;
  height: 96px;
  border-radius: 50%;
  background: linear-gradient(135deg, #FFE4C4, #FFC9D9);
  background-size: cover;
  background-position: center;
  border: 3px solid transparent;
  transition: all .2s;
  box-shadow: 0 2px 8px rgba(46, 26, 22, 0.08);
  display: flex;
  align-items: center;
  justify-content: center;
}
.cat-visual-nome {
  font-size: .85rem;
  font-weight: 600;
  color: var(--texto);
  text-align: center;
  line-height: 1.2;
}

/* === BADGES NOS PRODUTOS === */
.produto-img { position: relative; }
.produto-badge {
  position: absolute;
  top: .75rem;
  left: .75rem;
  padding: .3rem .7rem;
  border-radius: 999px;
  font-size: .7rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: .03em;
  z-index: 2;
  box-shadow: 0 2px 6px rgba(0, 0, 0, 0.15);
}
.produto-badge.top { background: var(--primaria); color: white; }
.produto-badge.novo { background: #2FA36B; color: white; }

/* === COMO FUNCIONA === */
.como-funciona-section {
  padding: 4rem 0;
  background: linear-gradient(180deg, rgba(255, 196, 61, 0.08) 0%, transparent 100%);
}
.passos-grid {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 2rem;
  max-width: 900px;
  margin: 2.5rem auto 0;
}
@media (max-width: 768px) { .passos-grid { grid-template-columns: 1fr; gap: 1.5rem; } }
.passo { text-align: center; }
.passo-icon {
  width: 72px;
  height: 72px;
  border-radius: 50%;
  background: linear-gradient(135deg, var(--primaria), var(--primaria-escura));
  color: white;
  display: flex;
  align-items: center;
  justify-content: center;
  margin: 0 auto 1rem;
  font-family: Fraunces, serif;
  font-size: 1.75rem;
  font-weight: 900;
  box-shadow: 0 8px 24px rgba(201, 24, 74, 0.25);
}
.passo h3 {
  font-family: Fraunces, serif;
  font-size: 1.25rem;
  margin-bottom: .4rem;
  color: var(--texto);
}
.passo p { color: var(--texto-secundario); font-size: .95rem; }

/* === DEPOIMENTOS === */
.depoimentos-section { padding: 4rem 0; }
.depoimentos-grid {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 1.5rem;
  margin-top: 2.5rem;
}
@media (max-width: 768px) { .depoimentos-grid { grid-template-columns: 1fr; } }
.depoimento-card {
  background: white;
  border-radius: 16px;
  padding: 1.5rem;
  box-shadow: 0 4px 16px rgba(46, 26, 22, 0.08);
  border-left: 4px solid var(--acento);
}
.depoimento-stars { font-size: 1.1rem; color: #FFC43D; margin-bottom: .75rem; letter-spacing: 2px; }
.depoimento-card p {
  color: var(--texto);
  font-style: italic;
  margin-bottom: 1rem;
  line-height: 1.6;
  font-size: .95rem;
}
.depoimento-author strong { display: block; color: var(--texto); margin-bottom: .15rem; font-size: .95rem; }
.depoimento-author span { font-size: .8rem; color: var(--texto-secundario); }

/* === CTA BANNER === */
.cta-banner-section { padding: 3rem 0 4rem; }
.cta-inner {
  background: linear-gradient(135deg, #2E1A16 0%, #4A2E1F 100%);
  border-radius: 24px;
  padding: 3rem 2rem;
  text-align: center;
  color: white;
  position: relative;
  overflow: hidden;
}
.cta-inner::before {
  content: "";
  position: absolute;
  top: -50%;
  right: -20%;
  width: 300px;
  height: 300px;
  border-radius: 50%;
  background: radial-gradient(circle, rgba(201, 24, 74, 0.4), transparent 70%);
  pointer-events: none;
}
.cta-inner::after {
  content: "";
  position: absolute;
  bottom: -40%;
  left: -10%;
  width: 250px;
  height: 250px;
  border-radius: 50%;
  background: radial-gradient(circle, rgba(255, 196, 61, 0.2), transparent 70%);
  pointer-events: none;
}
.cta-inner h2 {
  font-family: Fraunces, serif;
  font-size: clamp(1.5rem, 4vw, 2.2rem);
  margin-bottom: .5rem;
  font-weight: 900;
  position: relative;
}
.cta-inner p {
  font-size: 1.05rem;
  margin-bottom: 1.75rem;
  opacity: 0.9;
  position: relative;
}
.cta-inner .btn-primario {
  padding: 1rem 2.25rem;
  font-size: 1rem;
  position: relative;
}
'@

# === 3. UI extras: renderProdutoCard com badges ===
Write-Host ""
Write-Host "=== 3. renderProdutoCard com badges ===" -ForegroundColor Cyan

$uixPath = "public\js\ui-extras.js"
$uix = Read-File $uixPath

if ($uix -notmatch 'produto-badge') {
    $oldCard = @'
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
'@
    $newCard = @'
function renderProdutoCard(p) {
  const img = p.imagem_url ? 'style="background-image:url(\'' + p.imagem_url + '\')"' : '';
  const placeholder = p.imagem_url ? '' : '<span class="produto-img-placeholder">DG</span>';
  const btn = p.estoque > 0
    ? '<button class="btn btn-primario btn-sm" data-add="' + p.id + '" type="button">+ Adicionar</button>'
    : '<span class="esgotado">Esgotado</span>';
  let badges = '';
  if (p.badge_top) badges += '<span class="produto-badge top">\u2605 Mais pedido</span>';
  else if (p.badge_novo) badges += '<span class="produto-badge novo">\u2728 Novo</span>';
  return '<div class="produto-card" data-produto-id="' + p.id + '">' +
    '<div class="produto-img" ' + img + '>' + badges + placeholder + '</div>' +
    '<div class="produto-body">' +
    '<h3>' + p.nome + '</h3>' +
    '<p class="produto-desc">' + (p.descricao || '') + '</p>' +
    '<div class="produto-footer">' +
    '<strong class="produto-preco">R$ ' + Number(p.preco).toFixed(2).replace('.', ',') + '</strong>' +
    btn + '</div></div></div>';
}
'@
    if ($uix.Contains($oldCard)) {
        $uix = $uix.Replace($oldCard, $newCard)
        Write-File $uixPath $uix
        Write-Host "  OK  renderProdutoCard com badges" -ForegroundColor Green
    } else {
        Write-Host "  SKIP renderProdutoCard (padrao nao bateu - usando regex)" -ForegroundColor Yellow
        $uix = $uix -replace '(?s)function renderProdutoCard\(p\) \{.*?\r?\n\}', $newCard
        Write-File $uixPath $uix
        Write-Host "  OK  renderProdutoCard (via regex)" -ForegroundColor Green
    }
}

# === 4. app.js: categorias visuais + hero badge ===
Write-Host ""
Write-Host "=== 4. app.js: categorias visuais ===" -ForegroundColor Cyan

$appJsPath = "public\js\app.js"
$appJs = Read-File $appJsPath

if ($appJs -notmatch 'CATEGORY_IMAGES') {
    $novaFn = @'
const CATEGORY_IMAGES = {
  'Lanches': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=400&q=80',
  'Doces': 'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?auto=format&fit=crop&w=400&q=80',
  'Bebidas': 'https://images.unsplash.com/photo-1572490122747-3968b75cc699?auto=format&fit=crop&w=400&q=80',
  'Combos': 'https://images.unsplash.com/photo-1572802419224-296b0aeee0d9?auto=format&fit=crop&w=400&q=80'
};

function renderizarCategorias() {
  const el = document.getElementById('categorias');
  if (!el) return;
  el.classList.remove('categorias-pills');
  el.classList.add('categorias-visuais');
  let html = '<button class="cat-visual ' + (categoriaAtiva === null ? 'active' : '') + '" data-cat="" type="button">' +
    '<div class="cat-visual-img" style="background:linear-gradient(135deg,#C9184A,#E8892F)"><span style="color:white;font-size:1.4rem;font-weight:900">DG</span></div>' +
    '<span class="cat-visual-nome">Todas</span></button>';
  html += categoriasCache.map(c => {
    const img = CATEGORY_IMAGES[c.nome] || '';
    const active = categoriaAtiva === c.id ? 'active' : '';
    return '<button class="cat-visual ' + active + '" data-cat="' + c.id + '" type="button">' +
      '<div class="cat-visual-img"' + (img ? ' style="background-image:url(\'' + img + '\')"' : '') + '></div>' +
      '<span class="cat-visual-nome">' + c.nome + '</span></button>';
  }).join('');
  el.innerHTML = html;
  el.querySelectorAll('.cat-visual').forEach(btn => {
    btn.addEventListener('click', () => {
      const v = btn.dataset.cat;
      const novo = v === '' ? null : Number(v);
      categoriaAtiva = (categoriaAtiva === novo) ? null : novo;
      renderizarCategorias();
      carregarProdutos();
    });
  });
}
'@
    $appJs = $appJs -replace '(?s)function renderizarCategorias\(\) \{.*?\r?\n\}', $novaFn
    Write-File $appJsPath $appJs
    Write-Host "  OK  renderizarCategorias (visual cards)" -ForegroundColor Green
}

# Atualiza mostrarTempoInfo pra tambem atualizar badge do hero
if ($appJs -notmatch 'hero-badge-text') {
    $oldTempoFn = @'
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
'@
    $newTempoFn = @'
async function mostrarTempoInfo() {
  try {
    const cfg = await getConfig();
    const el = document.getElementById('tempo-info');
    if (el) {
      const partes = [];
      if (cfg.tempo_entrega_min) partes.push('Entrega em ~' + cfg.tempo_entrega_min + ' min');
      if (cfg.tempo_retirada_min) partes.push('Retirada em ~' + cfg.tempo_retirada_min + ' min');
      if (partes.length > 0) {
        el.textContent = partes.join(' \u00b7 ');
        el.classList.remove('hidden');
      }
    }
    const badge = document.getElementById('hero-badge-text');
    if (badge && cfg.tempo_entrega_min) {
      badge.textContent = 'Entrega em ~' + cfg.tempo_entrega_min + 'min';
    }
  } catch {}
}
'@
    if ($appJs.Contains($oldTempoFn)) {
        $appJs = $appJs.Replace($oldTempoFn, $newTempoFn)
        Write-File $appJsPath $appJs
        Write-Host "  OK  mostrarTempoInfo (hero badge)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP mostrarTempoInfo (padrao nao bateu)" -ForegroundColor Yellow
    }
}

# === 5. index.html: hero split + novas secoes ===
Write-Host ""
Write-Host "=== 5. index.html: hero + como funciona + depoimentos + CTA ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$idx = Read-File $idxPath

# 5a. Link CSS home-wow
if ($idx -notmatch 'home-wow\.css') {
    if ($idx -match 'ui-extras\.css') {
        $idx = $idx.Replace('<link rel="stylesheet" href="/css/ui-extras.css">', '<link rel="stylesheet" href="/css/ui-extras.css">
  <link rel="stylesheet" href="/css/home-wow.css">')
    } else {
        $idx = $idx.Replace('</head>', '  <link rel="stylesheet" href="/css/home-wow.css">
</head>')
    }
    Write-Host "  OK  home-wow.css linkado" -ForegroundColor Green
}

# 5b. Novo hero
$novoHero = @'
<section class="hero-section">
    <div class="container hero-split">
      <div class="hero-text">
        <span class="badge">Artesanal</span>
        <h1>Bateu a gula?<br>A gente resolve.</h1>
        <p>Lanches, doces e bebidas feitos com carinho, entregues rapidinho na sua porta.</p>
        <div class="hero-ctas">
          <a href="#cardapio" class="btn btn-primario btn-lg">Ver card&aacute;pio</a>
        </div>
        <div class="hero-social-proof">
          <span class="hero-stars">&#9733;&#9733;&#9733;&#9733;&#9733;</span>
          <span><strong>4.9</strong> &middot; 500+ avalia&ccedil;&otilde;es</span>
        </div>
        <p id="tempo-info" class="tempo-info hidden"></p>
      </div>
      <div class="hero-image">
        <img src="https://images.unsplash.com/photo-1571091718767-18b5b1457add?auto=format&fit=crop&w=800&q=80" alt="X-Burger delicioso">
        <div class="hero-badge-floating">
          <span>&#8986;</span>
          <span id="hero-badge-text">Entrega em ~40min</span>
        </div>
      </div>
    </div>
  </section>
'@
$idx = $idx -replace '(?s)<section class="hero-section">.*?</section>', $novoHero
Write-Host "  OK  hero substituido" -ForegroundColor Green

# 5c. Como funciona + Depoimentos antes do sobre
if ($idx -notmatch 'como-funciona-section') {
    $comoEDep = @'
<section class="como-funciona-section">
    <div class="container">
      <h2 class="section-title" style="text-align:center">Como funciona</h2>
      <div class="passos-grid">
        <div class="passo">
          <div class="passo-icon">1</div>
          <h3>Escolha</h3>
          <p>Monte seu pedido do jeito que voc&ecirc; gosta</p>
        </div>
        <div class="passo">
          <div class="passo-icon">2</div>
          <h3>Pague</h3>
          <p>Pix, dinheiro ou cart&atilde;o na entrega</p>
        </div>
        <div class="passo">
          <div class="passo-icon">3</div>
          <h3>Receba</h3>
          <p>Entregamos rapidinho na sua porta</p>
        </div>
      </div>
    </div>
  </section>

  <section class="depoimentos-section">
    <div class="container">
      <h2 class="section-title" style="text-align:center">O que dizem</h2>
      <div class="depoimentos-grid">
        <div class="depoimento-card">
          <div class="depoimento-stars">&#9733;&#9733;&#9733;&#9733;&#9733;</div>
          <p>"Melhor X-Burger da regi&atilde;o! Chega quentinho e r&aacute;pido."</p>
          <div class="depoimento-author"><strong>Mariana S.</strong><span>Cliente desde 2023</span></div>
        </div>
        <div class="depoimento-card">
          <div class="depoimento-stars">&#9733;&#9733;&#9733;&#9733;&#9733;</div>
          <p>"Os doces s&atilde;o maravilhosos. O brownie recheado &eacute; viciante!"</p>
          <div class="depoimento-author"><strong>Jo&atilde;o P.</strong><span>Cliente fiel</span></div>
        </div>
        <div class="depoimento-card">
          <div class="depoimento-stars">&#9733;&#9733;&#9733;&#9733;&#9733;</div>
          <p>"Atendimento excelente e entrega super r&aacute;pida. Recomendo!"</p>
          <div class="depoimento-author"><strong>Camila R.</strong><span>Cliente desde 2024</span></div>
        </div>
      </div>
    </div>
  </section>

  <section id="sobre"
'@
    if ($idx -match '<section id="sobre"') {
        $idx = $idx -replace '<section id="sobre"', $comoEDep
        Write-Host "  OK  como funciona + depoimentos (antes do sobre)" -ForegroundColor Green
    } else {
        # fallback: antes do toast
        $idx = $idx -replace '<div id="toast"', ($comoEDep.Replace('<section id="sobre"','') + '  <div id="toast"')
        Write-Host "  OK  como funciona + depoimentos (fallback: antes do toast)" -ForegroundColor Green
    }
}

# 5d. CTA banner antes do toast
if ($idx -notmatch 'cta-banner-section') {
    $ctaBlock = @'
<section class="cta-banner-section">
    <div class="container">
      <div class="cta-inner">
        <h2>Bateu a fome?</h2>
        <p>Pe&ccedil;a agora e receba em minutos</p>
        <a href="#cardapio" class="btn btn-primario">Pe&ccedil;a agora</a>
      </div>
    </div>
  </section>

  <div id="toast"
'@
    $idx = $idx -replace '<div id="toast"', $ctaBlock
    Write-Host "  OK  CTA banner (antes do toast)" -ForegroundColor Green
}

Write-File $idxPath $idx

# === 6. Testes ===
Write-Host ""
Write-Host "=== 6. Testes ===" -ForegroundColor Cyan

New-File "tests/api-design-a.spec.js" @'
import { test, expect } from '@playwright/test';

test.describe('Design Phase A', () => {
  test('API retorna badges nos produtos', async ({ request }) => {
    const r = await request.get('/api/produtos');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.produtos.length).toBeGreaterThan(0);
    const p = data.produtos[0];
    expect(typeof p.badge_top).toBe('boolean');
    expect(typeof p.badge_novo).toBe('boolean');
  });

  test('home tem hero com imagem', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.hero-image img')).toBeVisible();
    await expect(page.locator('.hero-badge-floating')).toBeVisible();
    await expect(page.locator('.hero-social-proof')).toBeVisible();
  });

  test('home tem secao como funciona', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.como-funciona-section')).toBeVisible();
    await expect(page.locator('.passos-grid .passo')).toHaveCount(3);
  });

  test('home tem depoimentos', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.depoimentos-section')).toBeVisible();
    await expect(page.locator('.depoimento-card')).toHaveCount(3);
  });

  test('home tem CTA banner', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.cta-banner-section')).toBeVisible();
    await expect(page.locator('.cta-inner')).toBeVisible();
  });

  test('categorias sao visuais (nao pills)', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('#categorias .cat-visual', { timeout: 5000 });
    await expect(page.locator('#categorias .cat-visual')).not.toHaveCount(0);
  });
});
'@

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "DESIGN PHASE A aplicada!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Hero split (texto + imagem grande + badge flutuante)" -ForegroundColor White
Write-Host "  2. Categorias visuais (cards redondos com fotos)" -ForegroundColor White
Write-Host "  3. Badges nos produtos (Mais pedido / Novo)" -ForegroundColor White
Write-Host "  4. Secao 'Como funciona' (3 passos)" -ForegroundColor White
Write-Host "  5. Depoimentos (3 cards com estrelas)" -ForegroundColor White
Write-Host "  6. CTA banner final escuro" -ForegroundColor White
Write-Host "  7. Testes: +6 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 84 passed)" -ForegroundColor Yellow
Write-Host "  3) Ctrl+Shift+R na home e veja a magica!" -ForegroundColor Yellow