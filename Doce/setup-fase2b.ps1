# setup-fase2b.ps1 - Fase 2B: promo banner + sobre + toast icone + skeleton admin
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$cc = [char]0x00E7
$ot = [char]0x00F5
$aa = [char]0x00E1
$at = [char]0x00E3

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

# === 1. settingsController: mais campos publicos ===
Write-Host ""
Write-Host "=== 1. settingsController ===" -ForegroundColor Cyan

$scPath = "src\controllers\settingsController.js"
$sc = Read-File $scPath
if (-not $sc.Contains('promo_ativo')) {
    $sc = $sc.Replace(
        "const PUBLICAS = ['tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'whatsapp_loja', 'nome_loja', 'endereco_loja'];",
        "const PUBLICAS = ['tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'whatsapp_loja', 'nome_loja', 'endereco_loja', 'promo_ativo', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_ativo', 'sobre_titulo', 'sobre_texto'];"
    )
    Write-File $scPath $sc
    Write-Host "  OK  novos campos em PUBLICAS" -ForegroundColor Green
}

# === 2. migrations: adicionar defaults ===
Write-Host ""
Write-Host "=== 2. migrations ===" -ForegroundColor Cyan

$migPath = "src\config\migrations.js"
$mig = Read-File $migPath
if (-not $mig.Contains('promo_ativo')) {
    $oldInsert = "    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('endereco_loja', 'Rua Exemplo, 123 - Centro, Sao Paulo - SP')`");"
    $newInsert = @"
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('endereco_loja', 'Rua Exemplo, 123 - Centro, Sao Paulo - SP')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_ativo', '0')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_titulo', 'Promo${cc}${ot} do dia')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_subtitulo', 'Confira a oferta especial de hoje!')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_cor', 'primaria')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_ativo', '0')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_titulo', 'Sobre a Doce Gula')`");
    db.exec(`"INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_texto', 'Lanches e doces artesanais feitos com carinho. Ingredientes frescos, receitas de fam${iA}lia.')`");
"@
    if ($mig.Contains($oldInsert)) {
        $mig = $mig.Replace($oldInsert, $newInsert)
        Write-File $migPath $mig
        Write-Host "  OK  defaults adicionados" -ForegroundColor Green
    } else {
        Write-Host "  SKIP padrao nao encontrado - sera adicionado na proxima inicializacao via seed" -ForegroundColor Yellow
    }
}

# === 3. Admin configuracoes: campos promo + sobre ===
Write-Host ""
Write-Host "=== 3. Admin configuracoes ===" -ForegroundColor Cyan

$cfgHtmlPath = "public\admin\configuracoes.html"
$cfgHtml = Read-File $cfgHtmlPath
if (-not $cfgHtml.Contains('promo_ativo')) {
    $oldFormEnd = '            <button type="submit" class="btn-admin btn-admin-primary btn-block" style="margin-top:1rem">Salvar configuracoes</button>'
    $newFormBlock = @'
            <hr style="border:none;border-top:1px solid var(--borda);margin:1.5rem 0">
            <h3 style="font-size:1rem;margin-bottom:.75rem">Promocao do dia</h3>
            <label style="flex-direction:row;align-items:center;gap:.5rem;font-weight:500">
              <input type="checkbox" id="promo_ativo" style="width:auto"> Mostrar banner de promocao na home
            </label>
            <label>Titulo do banner <input type="text" id="promo_titulo" placeholder="Promocao do dia"></label>
            <label>Subtitulo <input type="text" id="promo_subtitulo" placeholder="Confira a oferta especial de hoje!"></label>
            <label>Cor do banner
              <select id="promo_cor">
                <option value="primaria">Vermelho (primaria)</option>
                <option value="secundaria">Laranja (secundaria)</option>
                <option value="acento">Amarelo (acento)</option>
              </select>
            </label>

            <hr style="border:none;border-top:1px solid var(--borda);margin:1.5rem 0">
            <h3 style="font-size:1rem;margin-bottom:.75rem">Sobre a loja</h3>
            <label style="flex-direction:row;align-items:center;gap:.5rem;font-weight:500">
              <input type="checkbox" id="sobre_ativo" style="width:auto"> Mostrar secao "Sobre" na home
            </label>
            <label>Titulo <input type="text" id="sobre_titulo" placeholder="Sobre a Doce Gula"></label>
            <label>Texto <textarea id="sobre_texto" rows="3" placeholder="Conte a historia da loja..."></textarea></label>

            <button type="submit" class="btn-admin btn-admin-primary btn-block" style="margin-top:1rem">Salvar configuracoes</button>
'@
    if ($cfgHtml.Contains($oldFormEnd)) {
        $cfgHtml = $cfgHtml.Replace($oldFormEnd, $newFormBlock)
        Write-File $cfgHtmlPath $cfgHtml
        Write-Host "  OK  configuracoes.html (campos promo + sobre)" -ForegroundColor Green
    }
}

$cfgJsPath = "public\js\admin-configuracoes.js"
$cfgJs = Read-File $cfgJsPath
if (-not $cfgJs.Contains('promo_ativo')) {
    $oldCampos1 = "    const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa'];"
    $newCampos1 = "    const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_titulo', 'sobre_texto'];
    const checkboxes = ['promo_ativo', 'sobre_ativo'];"
    $cfgJs = $cfgJs.Replace($oldCampos1, $newCampos1)

    $oldLoad = "    for (const k of campos) {
      const el = document.getElementById(k);
      if (el && data[k] !== undefined) el.value = data[k];
    }"
    $newLoad = "    for (const k of campos) {
      const el = document.getElementById(k);
      if (el && data[k] !== undefined) el.value = data[k];
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) el.checked = data[k] === '1';
    }"
    $cfgJs = $cfgJs.Replace($oldLoad, $newLoad)

    $oldSave = "    for (const k of campos) {
      const el = document.getElementById(k);
      if (el) body[k] = el.value;
    }"
    $newSave = "    for (const k of campos) {
      const el = document.getElementById(k);
      if (el) body[k] = el.value;
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) body[k] = el.checked ? '1' : '0';
    }"
    $cfgJs = $cfgJs.Replace($oldSave, $newSave)

    Write-File $cfgJsPath $cfgJs
    Write-Host "  OK  admin-configuracoes.js" -ForegroundColor Green
}

# === 4. Home: secoes banner promo + sobre ===
Write-Host ""
Write-Host "=== 4. Home: banner + sobre ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$idx = Read-File $idxPath
if (-not $idx.Contains('id="promo-banner"')) {
    # Banner promo depois do hero
    $oldCardapio = '<section id="mais-pedidos" class="mais-pedidos-section hidden">'
    $newPromoBanner = @'
<section id="promo-banner" class="promo-banner hidden">
    <div class="container">
      <div class="promo-inner" id="promo-inner">
        <div class="promo-text">
          <h2 id="promo-titulo"></h2>
          <p id="promo-subtitulo"></p>
        </div>
        <a href="#cardapio" class="promo-cta">Ver cardapio</a>
      </div>
    </div>
  </section>

  <section id="mais-pedidos" class="mais-pedidos-section hidden">
'@
    if ($idx.Contains($oldCardapio)) {
        $idx = $idx.Replace($oldCardapio, $newPromoBanner)
    }

    # Secao sobre antes do #toast (antes do footer efetivo)
    $oldToast = '<div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>'
    $newSobre = @'
<section id="sobre" class="sobre-section hidden">
    <div class="container sobre-grid">
      <div class="sobre-texto">
        <h2 id="sobre-titulo-h"></h2>
        <p id="sobre-texto-p"></p>
      </div>
    </div>
  </section>

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>
'@
    if ($idx.Contains($oldToast)) {
        $idx = $idx.Replace($oldToast, $newSobre)
    }

    Write-File $idxPath $idx
    Write-Host "  OK  index.html (banner promo + sobre)" -ForegroundColor Green
}

# === 5. CSS: banner + sobre + toast icone ===
Write-Host ""
Write-Host "=== 5. CSS ===" -ForegroundColor Cyan

$uiCssPath = "public\css\ui-extras.css"
$uiCss = Read-File $uiCssPath
if (-not $uiCss.Contains('.promo-banner')) {
    $newCss = @'

/* === PROMO BANNER === */
.promo-banner {
  padding: 2rem 0;
  margin: 0;
}
.promo-inner {
  background: linear-gradient(135deg, #C9184A, #8B0F33);
  color: white;
  border-radius: 20px;
  padding: 2rem 2.5rem;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 1.5rem;
  flex-wrap: wrap;
  box-shadow: 0 8px 24px rgba(201,24,74,.25);
}
.promo-inner.cor-secundaria {
  background: linear-gradient(135deg, #E8892F, #C76D1A);
  box-shadow: 0 8px 24px rgba(232,137,47,.25);
}
.promo-inner.cor-acento {
  background: linear-gradient(135deg, #FFC43D, #E8A93F);
  color: #2E1A16;
  box-shadow: 0 8px 24px rgba(255,196,61,.3);
}
.promo-inner.cor-acento .promo-cta { background: #2E1A16; color: #FFC43D; }
.promo-text { flex: 1; min-width: 200px; }
.promo-text h2 {
  font-family: Fraunces, serif;
  font-size: 1.8rem;
  font-weight: 900;
  margin-bottom: .35rem;
}
.promo-text p { font-size: 1rem; opacity: .95; }
.promo-cta {
  padding: .85rem 1.75rem;
  background: white;
  color: #C9184A;
  border-radius: 999px;
  font-weight: 700;
  text-decoration: none;
  white-space: nowrap;
  transition: transform .15s;
}
.promo-cta:hover { transform: translateY(-2px); }

/* === SOBRE === */
.sobre-section {
  padding: 3.5rem 0;
  background: rgba(255,196,61,.06);
  border-top: 1px solid rgba(46,26,22,.05);
  border-bottom: 1px solid rgba(46,26,22,.05);
  margin-top: 3rem;
}
.sobre-grid {
  max-width: 720px;
  text-align: center;
}
.sobre-texto h2 {
  font-family: Fraunces, serif;
  font-size: 2rem;
  font-weight: 900;
  color: var(--primaria, #C9184A);
  margin-bottom: 1rem;
}
.sobre-texto p {
  font-size: 1.05rem;
  color: var(--texto-secundario, #8A6F68);
  line-height: 1.7;
  white-space: pre-line;
}

/* === TOAST COM ICONE === */
.toast { display: flex; align-items: center; gap: .65rem; }
.toast-icone {
  width: 22px;
  height: 22px;
  border-radius: 50%;
  background: rgba(255,255,255,.25);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-weight: 800;
  font-size: .8rem;
  flex-shrink: 0;
}

@media (max-width: 640px) {
  .promo-inner { padding: 1.5rem 1.25rem; }
  .promo-text h2 { font-size: 1.35rem; }
  .promo-cta { width: 100%; text-align: center; }
  .sobre-texto h2 { font-size: 1.5rem; }
}
'@
    $uiCss = $uiCss + $newCss
    Write-File $uiCssPath $uiCss
    Write-Host "  OK  ui-extras.css (promo + sobre + toast)" -ForegroundColor Green
}

# === 6. Toast melhorado em api.js e admin-common.js ===
Write-Host ""
Write-Host "=== 6. Toast melhorado ===" -ForegroundColor Cyan

# api.js
$apiJsPath = "public\js\api.js"
$apiJs = Read-File $apiJsPath
if (-not $apiJs.Contains('toast-icone')) {
    $oldToast = @'
function toast(mensagem, tipo) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
'@
    $newToast = @'
function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  const t = tipo || 'sucesso';
  const icones = { sucesso: 'OK', erro: 'X', aviso: '!' };
  el.innerHTML = '<span class="toast-icone">' + (icones[t] || 'OK') + '</span><span>' + mensagem + '</span>';
  el.className = 'toast ' + t;
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
'@
    if ($apiJs.Contains($oldToast)) {
        $apiJs = $apiJs.Replace($oldToast, $newToast)
        Write-File $apiJsPath $apiJs
        Write-Host "  OK  api.js (toast com icone)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP api.js (padrao nao encontrado)" -ForegroundColor Yellow
    }
}

# admin-common.js
$acJsPath = "public\js\admin-common.js"
$acJs = Read-File $acJsPath
if (-not $acJs.Contains('toast-icone')) {
    $oldAdminToast = @'
function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
'@
    $newAdminToast = @'
function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  const t = tipo || 'sucesso';
  const icones = { sucesso: 'OK', erro: 'X', aviso: '!' };
  el.innerHTML = '<span class="toast-icone">' + (icones[t] || 'OK') + '</span><span>' + mensagem + '</span>';
  el.className = 'toast ' + t;
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
'@
    if ($acJs.Contains($oldAdminToast)) {
        $acJs = $acJs.Replace($oldAdminToast, $newAdminToast)
        Write-File $acJsPath $acJs
        Write-Host "  OK  admin-common.js (toast com icone)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP admin-common.js (padrao nao encontrado)" -ForegroundColor Yellow
    }
}

# === 7. app.js: carregar promo + sobre ===
Write-Host ""
Write-Host "=== 7. app.js: promo + sobre ===" -ForegroundColor Cyan

$appJsPath = "public\js\app.js"
$appJs = Read-File $appJsPath
if (-not $appJs.Contains('carregarPromo')) {
    $appJs = $appJs.Replace(
        'document.addEventListener(''DOMContentLoaded'', () => {',
        'document.addEventListener(''DOMContentLoaded'', () => {
  carregarPromo();
  carregarSobre();'
    )
    $appJs = $appJs + @'

async function carregarPromo() {
  try {
    const cfg = await getConfig();
    if (cfg.promo_ativo !== '1') return;
    const banner = document.getElementById('promo-banner');
    const inner = document.getElementById('promo-inner');
    if (!banner || !inner) return;
    document.getElementById('promo-titulo').textContent = cfg.promo_titulo || 'Promocao do dia';
    document.getElementById('promo-subtitulo').textContent = cfg.promo_subtitulo || '';
    if (cfg.promo_cor && cfg.promo_cor !== 'primaria') {
      inner.classList.add('cor-' + cfg.promo_cor);
    }
    banner.classList.remove('hidden');
  } catch {}
}

async function carregarSobre() {
  try {
    const cfg = await getConfig();
    if (cfg.sobre_ativo !== '1') return;
    const section = document.getElementById('sobre');
    if (!section) return;
    document.getElementById('sobre-titulo-h').textContent = cfg.sobre_titulo || 'Sobre a Doce Gula';
    document.getElementById('sobre-texto-p').textContent = cfg.sobre_texto || '';
    section.classList.remove('hidden');
  } catch {}
}
'@
    Write-File $appJsPath $appJs
    Write-Host "  OK  app.js (carregarPromo + carregarSobre)" -ForegroundColor Green
}

# === 8. Skeleton no kanban ===
Write-Host ""
Write-Host "=== 8. Skeleton no kanban ===" -ForegroundColor Cyan

$kanbanCssPath = "public\css\admin.css"
$kCss = Read-File $kanbanCssPath
if (-not $kCss.Contains('.kanban-skeleton')) {
    $kCssNovo = @'

/* === SKELETON KANBAN === */
@keyframes adminShimmer {
  0% { background-position: 200% 0; }
  100% { background-position: -200% 0; }
}
.kanban-skeleton {
  display: grid;
  grid-template-columns: repeat(6, minmax(240px, 1fr));
  gap: 1rem;
  overflow-x: auto;
  padding-bottom: 1rem;
}
.kanban-skeleton-col {
  background: #F0F0F3;
  border-radius: 14px;
  min-height: 400px;
  padding: .75rem;
  display: flex;
  flex-direction: column;
  gap: .65rem;
}
.kanban-skeleton-header {
  height: 20px;
  width: 60%;
  background: linear-gradient(90deg, #e4e4e8 0%, #d4d4d8 50%, #e4e4e8 100%);
  background-size: 200% 100%;
  animation: adminShimmer 1.5s infinite;
  border-radius: 6px;
  margin-bottom: .5rem;
}
.kanban-skeleton-card {
  background: white;
  border-radius: 10px;
  padding: .85rem;
  display: flex;
  flex-direction: column;
  gap: .4rem;
  min-height: 80px;
}
.kanban-skeleton-line {
  height: 12px;
  background: linear-gradient(90deg, #f0ece8 0%, #e4ded8 50%, #f0ece8 100%);
  background-size: 200% 100%;
  animation: adminShimmer 1.5s infinite;
  border-radius: 4px;
}
.kanban-skeleton-line.short { width: 40%; }
.kanban-skeleton-line.mid { width: 70%; }
'@
    $kCss = $kCss + $kCssNovo
    Write-File $kanbanCssPath $kCss
    Write-Host "  OK  admin.css (skeleton kanban)" -ForegroundColor Green
}

$apJsPath = "public\js\admin-pedidos.js"
$apJs = Read-File $apJsPath
if (-not $apJs.Contains('renderSkeletonKanban')) {
    $oldCarregar = @'
async function carregarPedidos(silencioso) {
  try {
    const data = await adminFetch('/pedidos?por_pagina=500');
'@
    $newCarregar = @'
function renderSkeletonKanban() {
  const kanban = document.getElementById('kanban');
  if (!kanban) return;
  let html = '<div class="kanban-skeleton">';
  for (let c = 0; c < 6; c++) {
    html += '<div class="kanban-skeleton-col">' +
      '<div class="kanban-skeleton-header"></div>' +
      '<div class="kanban-skeleton-card"><div class="kanban-skeleton-line mid"></div><div class="kanban-skeleton-line short"></div></div>' +
      '<div class="kanban-skeleton-card"><div class="kanban-skeleton-line mid"></div><div class="kanban-skeleton-line short"></div></div>' +
      '</div>';
  }
  html += '</div>';
  kanban.innerHTML = html;
}

async function carregarPedidos(silencioso) {
  if (!silencioso) renderSkeletonKanban();
  try {
    const data = await adminFetch('/pedidos?por_pagina=500');
'@
    if ($apJs.Contains($oldCarregar)) {
        $apJs = $apJs.Replace($oldCarregar, $newCarregar)
        Write-File $apJsPath $apJs
        Write-Host "  OK  admin-pedidos.js (skeleton)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP admin-pedidos.js (padrao nao encontrado)" -ForegroundColor Yellow
    }
}

# === 9. Testes ===
Write-Host ""
Write-Host "=== 9. Testes ===" -ForegroundColor Cyan

New-File "tests/api-fase2b.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Settings promo + sobre', () => {
  test('config publica inclui campos promo e sobre', async ({ request }) => {
    const r = await request.get('/api/config/publica');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data).toHaveProperty('promo_ativo');
    expect(data).toHaveProperty('promo_titulo');
    expect(data).toHaveProperty('sobre_ativo');
    expect(data).toHaveProperty('sobre_titulo');
  });

  test('admin ativa promo e home mostra banner', async ({ request, page }) => {
    const token = await adminToken(request);
    // Salva com promo ativa
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { promo_ativo: '1', promo_titulo: 'Promo TESTE', promo_subtitulo: 'Subtitulo TESTE', promo_cor: 'primaria' }
    });
    // Home carrega
    await page.goto('/');
    await page.waitForSelector('#promo-banner:not(.hidden)', { timeout: 5000 });
    await expect(page.locator('#promo-titulo')).toContainText('Promo TESTE');
    // Restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { promo_ativo: '0' }
    });
  });

  test('admin ativa sobre e home mostra secao', async ({ request, page }) => {
    const token = await adminToken(request);
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { sobre_ativo: '1', sobre_titulo: 'Sobre TESTE', sobre_texto: 'Texto de teste' }
    });
    await page.goto('/');
    await page.waitForSelector('#sobre:not(.hidden)', { timeout: 5000 });
    await expect(page.locator('#sobre-titulo-h')).toContainText('Sobre TESTE');
    // Restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { sobre_ativo: '0' }
    });
  });
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "FASE 2B aplicada!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Banner de promocao do dia (configuravel)" -ForegroundColor White
Write-Host "  2. Secao 'Sobre a loja' (configuravel)" -ForegroundColor White
Write-Host "  3. Toast com icone (OK/X/!)" -ForegroundColor White
Write-Host "  4. Skeleton no kanban de pedidos" -ForegroundColor White
Write-Host "  5. Testes: +3 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 78 passed)" -ForegroundColor Yellow
Write-Host "  3) Abra /admin/configuracoes.html - novas secoes 'Promocao' e 'Sobre'" -ForegroundColor Yellow