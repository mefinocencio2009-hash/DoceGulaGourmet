# setup-ux-fixes.ps1 - Admin no header + quick advance no kanban
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }
function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Apply-Replace {
    param([string]$content, [string]$old, [string]$new, [string]$label)
    if ($content.Contains($old)) { Write-Host "  OK  $label" -ForegroundColor Green; return $content.Replace($old, $new) }
    Write-Host "  AVISO  $label (nao bateu)" -ForegroundColor Yellow; return $content
}

Write-Host ""
Write-Host "=== 1. Botao Admin discreto no header ===" -ForegroundColor Cyan

$p = "public\index.html"
$c = Read-File $p

# Icone discreto de engrenagem (admin) ao lado do "Entrar"
$adminBtn = @'
<a href="/admin/login.html" class="btn-admin-top" title="Área do administrador" aria-label="Área do administrador">
          <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6Z"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.08a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82v.08a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"/></svg>
        </a>
        <span id="usuario-nome" class="usuario-nome"></span>
'@

if ($c -notmatch 'btn-admin-top') {
    $old = '<span id="usuario-nome" class="usuario-nome"></span>'
    $c = Apply-Replace $c $old $adminBtn "header admin button"
    Write-File $p $c
} else {
    Write-Host "  OK  ja existe" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=== 2. CSS do botao admin ===" -ForegroundColor Cyan

$p = "public\css\style.css"
$c = Read-File $p
if ($c -notmatch 'btn-admin-top') {
    $css = @'

/* Botao discreto de admin no header */
.btn-admin-top {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 36px;
  height: 36px;
  border-radius: 50%;
  color: var(--texto-secundario);
  opacity: 0.55;
  transition: opacity 0.15s, background 0.15s, color 0.15s;
  text-decoration: none;
}
.btn-admin-top:hover {
  opacity: 1;
  background: rgba(46, 26, 22, 0.06);
  color: var(--primaria);
}
@media (max-width: 640px) {
  .btn-admin-top { width: 32px; height: 32px; }
  .btn-admin-top svg { width: 14px; height: 14px; }
}
'@
    Write-File $p ($c + $css)
    Write-Host "  OK  style.css" -ForegroundColor Green
} else {
    Write-Host "  OK  ja existe" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=== 3. Quick advance no kanban ===" -ForegroundColor Cyan

$p = "public\js\admin-pedidos.js"
$c = Read-File $p

# Adicionar botao no card
$oldCard = @'
function renderCard(p) {
  const cls = classeTempo(p.criado_em, p.status);
  return '<div class="kanban-card tempo-' + classeTempo(p.criado_em, p.status) + '" draggable="true" data-id="' + p.id + '">' +
    '<div class="kanban-card-top"><span class="kanban-card-id">#' + p.id + '</span><span class="kanban-card-tempo ' + cls + '">' + tempoDesde(p.criado_em) + '</span></div>' +
    '<div class="kanban-card-cliente">' + esc(p.cliente_nome || 'Cliente') + '</div>' +
    '<div class="kanban-card-valor">' + fmtPreco(p.total) + '</div>' +
    '<div class="kanban-card-itens">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + ' - ' + p.forma_pagamento + '</div>' +
    '</div>';
}
'@
$newCard = @'
function renderCard(p) {
  const cls = classeTempo(p.criado_em, p.status);
  const proximo = PROXIMO[p.status];
  const labelProx = LABEL_PROXIMO[p.status] || 'Avan\u00e7ar';
  const quickBtn = proximo
    ? '<button class="kanban-quick-btn" data-quick-id="' + p.id + '" data-quick-status="' + p.status + '" type="button">' + labelProx + ' \u2192</button>'
    : '';
  return '<div class="kanban-card tempo-' + cls + '" draggable="true" data-id="' + p.id + '">' +
    '<div class="kanban-card-top"><span class="kanban-card-id">#' + p.id + '</span><span class="kanban-card-tempo ' + cls + '">' + tempoDesde(p.criado_em) + '</span></div>' +
    '<div class="kanban-card-cliente">' + esc(p.cliente_nome || 'Cliente') + '</div>' +
    '<div class="kanban-card-valor">' + fmtPreco(p.total) + '</div>' +
    '<div class="kanban-card-itens">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + ' - ' + p.forma_pagamento + '</div>' +
    quickBtn +
    '</div>';
}

async function quickAdvance(id, status, btn) {
  const proximo = PROXIMO[status];
  if (!proximo) return;
  setLoading(btn, true, '');
  try {
    const r = await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    if (r && r.cupons_fidelidade && r.cupons_fidelidade.length > 0) {
      toast('Pedido #' + id + ' avan\u00e7ado! Cliente ganhou cupom de fidelidade.');
    } else {
      toast('Pedido #' + id + ' \u2192 ' + (LABEL_PROXIMO[status] || proximo));
    }
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}
window.quickAdvance = quickAdvance;
'@

$c = Apply-Replace $c $oldCard $newCard "kanban quick button"

# Wire dos cliques (no renderKanban depois de attach drag handlers)
$oldBind = @'
  kanban.querySelectorAll('.kanban-card').forEach(card => {
    card.addEventListener('dragstart', (e) => {
'@
$newBind = @'
  kanban.querySelectorAll('.kanban-quick-btn').forEach(btn => {
    btn.addEventListener('click', (e) => {
      e.stopPropagation();
      quickAdvance(Number(btn.dataset.quickId), btn.dataset.quickStatus, btn);
    });
  });

  kanban.querySelectorAll('.kanban-card').forEach(card => {
    card.addEventListener('dragstart', (e) => {
'@
$c = Apply-Replace $c $oldBind $newBind "kanban wire quick buttons"

Write-File $p $c

Write-Host ""
Write-Host "=== 4. CSS do quick button ===" -ForegroundColor Cyan

$p = "public\css\admin.css"
$c = Read-File $p
if ($c -notmatch 'kanban-quick-btn') {
    $css = @'

/* Botao rapido de avancar no kanban */
.kanban-quick-btn {
  display: block;
  width: 100%;
  margin-top: .6rem;
  padding: .55rem .75rem;
  border-radius: 8px;
  border: none;
  background: var(--primaria);
  color: white;
  font-weight: 700;
  font-size: .82rem;
  cursor: pointer;
  transition: background .15s, transform .1s;
  text-align: center;
  font-family: inherit;
}
.kanban-quick-btn:hover { background: var(--primaria-escura); }
.kanban-quick-btn:active { transform: scale(.97); }
.kanban-quick-btn.loading { opacity: .6; pointer-events: none; }
'@
    Write-File $p ($c + $css)
    Write-Host "  OK  admin.css (quick button)" -ForegroundColor Green
} else {
    Write-Host "  OK  ja existe" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=== 5. Testes ===" -ForegroundColor Cyan

$testJs = @'
import { test, expect } from '@playwright/test';

test.describe('UX improvements', () => {
  test('header tem botao admin visivel', async ({ page }) => {
    await page.goto('/');
    const btn = page.locator('.btn-admin-top');
    await expect(btn).toBeVisible();
    const href = await btn.getAttribute('href');
    expect(href).toContain('/admin');
  });

  test('kanban card tem botao quick advance', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', 'admin@docegula.com');
    await page.fill('#senha', 'admin123');
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });

    // Cria um pedido via API para ter card no kanban
    const token = await page.evaluate(() => localStorage.getItem('token'));
    const prod = await page.request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + token },
      data: { nome: 'TesteQuick ' + Date.now(), preco: 10, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const email = 'quick-' + Date.now() + '@test.com';
    const reg = await page.request.post('/api/auth/register', { data: { nome: 'Quick', email, senha: 'senha123' } });
    const rd = await reg.json();
    await page.request.post('/api/auth/verificar-email', { data: { token: rd.debug_token } });

    await page.request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + rd.token },
      data: { itens: [{ produto_id: pid, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });

    await page.goto('/admin/pedidos.html');
    await page.waitForSelector('.kanban-quick-btn', { timeout: 5000 });
    expect(await page.locator('.kanban-quick-btn').count()).toBeGreaterThan(0);
  });
});
'@
New-File "tests\api-ux-fixes.spec.js" $testJs

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "UX fixes aplicados!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que mudou:" -ForegroundColor Yellow
Write-Host "  1. Icone de engrenagem discreto no header (vai pro /admin/login.html)" -ForegroundColor White
Write-Host "     - Sem precisar rolar ate o rodape" -ForegroundColor White
Write-Host "     - Sem atrapalhar o cliente (opacidade 55%, cinza)" -ForegroundColor White
Write-Host "  2. Kanban agora tem botao 'Confirmar ->' em cada card" -ForegroundColor White
Write-Host "     - Um clique avanca o status (nao precisa arrastar)" -ForegroundColor White
Write-Host "     - Drag-and-drop continua funcionando (opcional)" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+Shift+R em /admin/pedidos.html (nao precisa reiniciar)" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 120 passed)" -ForegroundColor Yellow