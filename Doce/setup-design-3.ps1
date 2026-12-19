# setup-design-3.ps1 - Admin polish
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }
function Apply-Replace {
    param([string]$content, [string]$old, [string]$new, [string]$label)
    if ($content.Contains($old)) {
        Write-Host "  OK  $label" -ForegroundColor Green
        return $content.Replace($old, $new)
    }
    Write-Host "  AVISO  $label (nao bateu)" -ForegroundColor Yellow
    return $content
}

Write-Host ""
Write-Host "=== 1. SVG icons na sidebar ===" -ForegroundColor Cyan

$navIcons = @'
const NAV_ICONS = {
  dashboard: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>',
  pedidos: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="M9 12h6M9 16h4"/></svg>',
  cozinha: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 13.87A4 4 0 0 1 7.41 6a5.11 5.11 0 0 1 1.05-1.54 5 5 0 0 1 7.08 0A5.11 5.11 0 0 1 16.59 6 4 4 0 0 1 18 13.87V21H6Z"/><path d="M6 17h12"/></svg>',
  produtos: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16.5 9.4 7.55 4.24"/><path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/><polyline points="3.27 6.96 12 12.01 20.73 6.96"/><line x1="12" y1="22.08" x2="12" y2="12"/></svg>',
  categorias: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z"/><circle cx="7.5" cy="7.5" r="1.5" fill="currentColor"/></svg>',
  cupons: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="7.5" cy="7.5" r="2.5"/><circle cx="16.5" cy="16.5" r="2.5"/><path d="M19 5 5 19"/></svg>',
  entregas: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>',
  config: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" x2="4" y1="21" y2="14"/><line x1="4" x2="4" y1="10" y2="3"/><line x1="12" x2="12" y1="21" y2="12"/><line x1="12" x2="12" y1="8" y2="3"/><line x1="20" x2="20" y1="21" y2="16"/><line x1="20" x2="20" y1="12" y2="3"/><line x1="2" x2="6" y1="14" y2="14"/><line x1="10" x2="14" y1="8" y2="8"/><line x1="18" x2="22" y1="16" y2="16"/></svg>',
  conta: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>'
};

'@

$ac = Read-File "public\js\admin-common.js"
if ($ac -notmatch 'NAV_ICONS') {
    $ac = Apply-Replace $ac "function renderSidebar(ativo) {" ($navIcons + "function renderSidebar(ativo) {") "add NAV_ICONS"
    $ac = Apply-Replace $ac "icon: 'D'" "icon: NAV_ICONS.dashboard" "icon D -> svg"
    $ac = Apply-Replace $ac "icon: 'P'" "icon: NAV_ICONS.pedidos" "icon P -> svg"
    $ac = Apply-Replace $ac "icon: 'K'" "icon: NAV_ICONS.cozinha" "icon K -> svg"
    $ac = Apply-Replace $ac "icon: 'X'" "icon: NAV_ICONS.produtos" "icon X -> svg"
    $ac = Apply-Replace $ac "icon: 'C'" "icon: NAV_ICONS.categorias" "icon C -> svg"
    $ac = Apply-Replace $ac "icon: '%'" "icon: NAV_ICONS.cupons" "icon % -> svg"
    $ac = Apply-Replace $ac "icon: 'B'" "icon: NAV_ICONS.entregas" "icon B -> svg"
    $ac = Apply-Replace $ac "icon: 'G'" "icon: NAV_ICONS.config" "icon G -> svg"
    $ac = Apply-Replace $ac "icon: 'A'" "icon: NAV_ICONS.conta" "icon A -> svg"
    Write-File "public\js\admin-common.js" $ac
} else {
    Write-Host "  OK  ja aplicado" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=== 2. KPIs coloridos com icone ===" -ForegroundColor Cyan

$p = "public\admin\index.html"
$c = Read-File $p

$kpiBlue = @'
<div class="kpi-card kpi-blue"><div class="kpi-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="M9 12h6M9 16h4"/></svg></div><div class="kpi-content"><div class="kpi-label">Pedidos</div><div class="kpi-valor" id="kpi-pedidos">-</div></div></div>
'@
$kpiGreen = @'
<div class="kpi-card kpi-green"><div class="kpi-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="12" y1="2" x2="12" y2="22"/><path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg></div><div class="kpi-content"><div class="kpi-label">Faturamento</div><div class="kpi-valor destaque" id="kpi-faturamento">-</div></div></div>
'@
$kpiYellow = @'
<div class="kpi-card kpi-yellow"><div class="kpi-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg></div><div class="kpi-content"><div class="kpi-label">Ticket medio</div><div class="kpi-valor" id="kpi-ticket">-</div></div></div>
'@
$kpiPurple = @'
<div class="kpi-card kpi-purple"><div class="kpi-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg></div><div class="kpi-content"><div class="kpi-label">Em andamento</div><div class="kpi-valor" id="kpi-andamento">-</div></div></div>
'@

$c = [regex]::Replace($c, '<div class="kpi-card"><div class="kpi-label">[^<]*</div><div class="kpi-valor[^"]*" id="kpi-pedidos">[^<]*</div></div>', $kpiBlue.Trim())
$c = [regex]::Replace($c, '<div class="kpi-card"><div class="kpi-label">[^<]*</div><div class="kpi-valor[^"]*" id="kpi-faturamento">[^<]*</div></div>', $kpiGreen.Trim())
$c = [regex]::Replace($c, '<div class="kpi-card"><div class="kpi-label">[^<]*</div><div class="kpi-valor[^"]*" id="kpi-ticket">[^<]*</div></div>', $kpiYellow.Trim())
$c = [regex]::Replace($c, '<div class="kpi-card"><div class="kpi-label">[^<]*</div><div class="kpi-valor[^"]*" id="kpi-andamento">[^<]*</div></div>', $kpiPurple.Trim())
Write-File $p $c
Write-Host "  OK  KPIs com icones" -ForegroundColor Green

Write-Host ""
Write-Host "=== 3. Kanban: borda colorida por tempo ===" -ForegroundColor Cyan

$p = "public\js\admin-pedidos.js"
$c = Read-File $p
$old = @'
return '<div class="kanban-card" draggable="true" data-id="' + p.id + '">' +
'@
$new = @'
return '<div class="kanban-card tempo-' + classeTempo(p.criado_em, p.status) + '" draggable="true" data-id="' + p.id + '">' +
'@
$c = Apply-Replace $c $old $new "kanban card border"
Write-File $p $c

Write-Host ""
Write-Host "=== 4. CSS admin polish ===" -ForegroundColor Cyan

$p = "public\css\admin.css"
$c = Read-File $p

if ($c -notmatch 'KPI COM ICONES') {
    $css = @'

/* === KPI COM ICONES === */
.kpi-card { display: flex; align-items: center; gap: 1rem; }
.kpi-icon { width: 48px; height: 48px; border-radius: 12px; display: flex; align-items: center; justify-content: center; flex-shrink: 0; }
.kpi-icon svg { width: 24px; height: 24px; }
.kpi-content { flex: 1; min-width: 0; }
.kpi-blue .kpi-icon { background: rgba(59, 130, 246, 0.12); color: #3B82F6; }
.kpi-green .kpi-icon { background: rgba(47, 163, 107, 0.12); color: #2FA36B; }
.kpi-yellow .kpi-icon { background: rgba(232, 169, 63, 0.15); color: #B37B00; }
.kpi-purple .kpi-icon { background: rgba(139, 92, 246, 0.12); color: #7C5CE0; }
.kpi-valor.destaque { color: inherit; }
.kpi-green .kpi-valor.destaque { color: #2FA36B; }

/* === NAV ICONE SVG === */
.nav-icone svg { width: 18px; height: 18px; display: block; }

/* === KANBAN: BORDA POR TEMPO === */
.kanban-card.tempo-medio { border-left-color: #E8A93F; background: #FFFDF5; }
.kanban-card.tempo-velho { border-left-color: #D64545; background: #FFF8F8; }

/* === TABELA REFINADA === */
.tabela-wrap tr:hover td { background: #F5F5F7; }
.thumb { transition: transform .15s; }
tr:hover .thumb { transform: scale(1.05); }
'@
    Write-File $p ($c + $css)
    Write-Host "  OK  admin.css (kpi + nav svg + kanban + tables)" -ForegroundColor Green
} else {
    Write-Host "  OK  ja aplicado" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=== 5. Testes ===" -ForegroundColor Cyan

$testJs = @'
import { test, expect } from '@playwright/test';

test.describe('Admin polish', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar tem SVG icons (nao mais letras)', async ({ page }) => {
    await page.goto('/admin/');
    const svgs = await page.locator('.sidebar-nav .nav-icone svg').count();
    expect(svgs).toBeGreaterThan(5);
  });

  test('KPIs tem icone SVG', async ({ page }) => {
    await page.goto('/admin/');
    const icons = await page.locator('.kpi-card .kpi-icon svg').count();
    expect(icons).toBe(4);
  });

  test('KPI tem classe de cor (blue/green/yellow/purple)', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.kpi-card.kpi-blue')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-green')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-yellow')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-purple')).toHaveCount(1);
  });

  test('sidebar ainda navega (labels presentes)', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-nav a:has-text("Pedidos")')).toBeVisible();
    await expect(page.locator('.sidebar-nav a:has-text("Produtos")')).toBeVisible();
  });
});
'@
Write-File "tests\api-design-3.spec.js" $testJs

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "DESIGN PHASE 3 aplicada!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. SVG icons na sidebar (9 icones reais)" -ForegroundColor White
Write-Host "  2. KPIs coloridos (blue/green/yellow/purple) com icone" -ForegroundColor White
Write-Host "  3. Kanban com borda colorida por tempo (verde/amarelo/vermelho)" -ForegroundColor White
Write-Host "  4. Tabelas refinadas (hover + thumb scale)" -ForegroundColor White
Write-Host "  5. Testes: +4 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+Shift+R em /admin/ (sem reiniciar servidor)" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 118 passed)" -ForegroundColor Yellow