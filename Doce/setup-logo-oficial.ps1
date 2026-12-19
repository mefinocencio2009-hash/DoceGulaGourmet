# setup-logo-oficial.ps1 - Recria e aplica a logo oficial Doce Gula Gourmet
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

# SVG do chapeu de chef (inline, herda cor via currentColor)
$hat = '<svg class="logo-hat" viewBox="0 0 100 100" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><g transform="rotate(-12 54 47)"><path d="M32 62 C20 62 14 50 22 42 C14 34 18 20 32 22 C34 10 48 6 56 12 C62 4 76 8 78 22 C90 22 94 36 86 44 C94 52 86 62 68 62 Z"/><path d="M36 62 L36 84 C36 88 39 90 43 90 L57 90 C61 90 64 88 64 84 L64 62"/><path d="M36 72 L64 72" stroke-width="2.5"/></g></svg>'
$lockup = $hat + '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span>'

# ============================================================
# 1. CSS da logo
# ============================================================
Write-Host "=== 1. CSS logo ===" -ForegroundColor Cyan

$logoCss = @'
/* === LOGO OFICIAL - DOCE GULA GOURMET === */
.logo {
  display: inline-flex;
  align-items: center;
  gap: .6rem;
  line-height: 1;
  letter-spacing: 0;
  text-decoration: none;
}
.logo-hat {
  width: 42px;
  height: 42px;
  color: var(--primaria, #C9184A);
  flex-shrink: 0;
}
.logo-text {
  display: flex;
  flex-direction: column;
  gap: 3px;
}
.logo-nome {
  font-family: 'Pacifico', 'Brush Script MT', cursive;
  font-size: 1.42rem;
  font-weight: 400;
  color: var(--primaria, #C9184A);
  line-height: 1;
  letter-spacing: 0;
}
.logo-sub {
  font-family: Inter, system-ui, sans-serif;
  font-size: .58rem;
  font-weight: 700;
  letter-spacing: .42em;
  color: var(--texto, #2E1A16);
  text-transform: uppercase;
  margin-left: 2px;
}

@media (max-width: 640px) {
  .site-header .logo { gap: .45rem; }
  .site-header .logo-hat { width: 32px; height: 32px; }
  .site-header .logo-nome { font-size: 1.08rem; }
  .site-header .logo-sub { font-size: .48rem; letter-spacing: .28em; }
}

/* Footer (fundo escuro) */
.site-footer .logo { display: inline-flex; margin-bottom: .6rem; }
.site-footer .logo-hat { color: #FFC43D; }
.site-footer .logo-nome { color: #FFF7EF; }
.site-footer .logo-sub { color: #FFC43D; }

/* Sidebar admin */
.sidebar-logo { display: flex; align-items: center; gap: .55rem; }
.sidebar-logo .logo-hat { width: 34px; height: 34px; color: var(--acento, #FFC43D); }
.sidebar-logo .logo-text { margin-left: 0; text-transform: none; letter-spacing: 0; }
.sidebar-logo .logo-nome {
  font-family: 'Pacifico', cursive;
  font-size: 1.02rem;
  color: #FFF7EF;
  font-weight: 400;
  letter-spacing: 0;
  text-transform: none;
  margin-left: 0;
}
.sidebar-logo .logo-sub {
  font-size: .46rem;
  letter-spacing: .3em;
  color: var(--acento, #FFC43D);
  font-weight: 700;
  text-transform: uppercase;
  margin-left: 0;
}
.sidebar-logo .admin-tag {
  font-size: .58rem;
  color: rgba(255, 255, 255, .5);
  font-weight: 600;
  letter-spacing: .12em;
  text-transform: uppercase;
  margin-left: .25rem;
}

/* Login admin */
.login-logo .logo-lockup {
  display: inline-flex;
  align-items: center;
  gap: .6rem;
  text-transform: none;
  letter-spacing: 0;
  font-size: inherit;
  color: inherit;
}
.login-logo .logo-hat { width: 46px; height: 46px; color: var(--primaria, #C9184A); }
.login-logo .logo-text { text-transform: none; letter-spacing: 0; margin-left: 0; }
.login-logo .logo-nome {
  font-family: 'Pacifico', cursive;
  font-size: 1.55rem;
  color: var(--primaria, #C9184A);
  font-weight: 400;
  letter-spacing: 0;
  text-transform: none;
  margin-left: 0;
}
.login-logo .logo-sub {
  font-size: .54rem;
  letter-spacing: .34em;
  color: var(--texto-sec, #6E6E73);
  font-weight: 700;
  text-transform: uppercase;
  margin-left: 0;
}
.login-logo .admin-tag {
  display: block;
  margin-top: .65rem;
  font-size: .66rem;
  color: var(--texto-sec, #6E6E73);
  letter-spacing: .16em;
  text-transform: uppercase;
  font-weight: 600;
  text-align: center;
}

/* Modo cozinha */
.cz-logo-lockup { display: flex; align-items: center; gap: .5rem; }
.cz-logo-lockup .logo-hat { width: 32px; height: 32px; color: var(--acento, #FFC43D); }
.cz-logo-lockup .logo-text { margin-left: 0; text-transform: none; letter-spacing: 0; }
.cz-logo-lockup .logo-nome {
  font-family: 'Pacifico', cursive;
  font-size: 1.02rem;
  color: #FFF7EF;
  font-weight: 400;
  letter-spacing: 0;
  text-transform: none;
  margin-left: 0;
}
.cz-logo-lockup .logo-sub {
  font-size: .46rem;
  letter-spacing: .3em;
  color: var(--acento, #FFC43D);
  font-weight: 700;
  text-transform: uppercase;
  margin-left: 0;
}
.cz-logo-lockup .cz-tag {
  font-size: .66rem;
  color: var(--texto-sec, #A69690);
  text-transform: uppercase;
  letter-spacing: .14em;
  font-weight: 600;
  margin-left: .3rem;
}
'@

Write-File "public\css\logo.css" $logoCss
Write-Host "  OK  public/css/logo.css" -ForegroundColor Green

# ============================================================
# 2. Icones PWA (chapeu)
# ============================================================
Write-Host "=== 2. Icones PWA ===" -ForegroundColor Cyan

$iconSvg = @'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect width="512" height="512" rx="112" fill="#C9184A"/>
  <g transform="translate(256 256) scale(4.1) translate(-54 -47)" fill="none" stroke="#FFF7EF" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">
    <g transform="rotate(-12 54 47)">
      <path d="M32 62 C20 62 14 50 22 42 C14 34 18 20 32 22 C34 10 48 6 56 12 C62 4 76 8 78 22 C90 22 94 36 86 44 C94 52 86 62 68 62 Z"/>
      <path d="M36 62 L36 84 C36 88 39 90 43 90 L57 90 C61 90 64 88 64 84 L64 62"/>
      <path d="M36 72 L64 72" stroke-width="2.5"/>
    </g>
  </g>
</svg>
'@

$iconMaskable = @'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect width="512" height="512" fill="#C9184A"/>
  <g transform="translate(256 256) scale(3.2) translate(-54 -47)" fill="none" stroke="#FFF7EF" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">
    <g transform="rotate(-12 54 47)">
      <path d="M32 62 C20 62 14 50 22 42 C14 34 18 20 32 22 C34 10 48 6 56 12 C62 4 76 8 78 22 C90 22 94 36 86 44 C94 52 86 62 68 62 Z"/>
      <path d="M36 62 L36 84 C36 88 39 90 43 90 L57 90 C61 90 64 88 64 84 L64 62"/>
      <path d="M36 72 L64 72" stroke-width="2.5"/>
    </g>
  </g>
</svg>
'@

Write-File "public\icons\icon.svg" $iconSvg
Write-File "public\icons\icon-maskable.svg" $iconMaskable
Write-Host "  OK  icones PWA atualizados (chapeu de chef)" -ForegroundColor Green

# ============================================================
# 3. Manifest
# ============================================================
Write-Host "=== 3. Manifest ===" -ForegroundColor Cyan

$manifest = @'
{
  "name": "Doce Gula Gourmet \u2014 Lanches, Pizzas e Doces",
  "short_name": "Doce Gula",
  "description": "Irresist\u00edvel do come\u00e7o ao fim. Lanches artesanais, pizzas, past\u00e9is, a\u00e7a\u00ed e sobremesas.",
  "start_url": "/",
  "display": "standalone",
  "background_color": "#FFF7EF",
  "theme_color": "#C9184A",
  "orientation": "portrait",
  "lang": "pt-BR",
  "icons": [
    { "src": "/icons/icon.svg", "sizes": "any", "type": "image/svg+xml", "purpose": "any" },
    { "src": "/icons/icon-maskable.svg", "sizes": "any", "type": "image/svg+xml", "purpose": "maskable" }
  ],
  "categories": ["food", "shopping"],
  "shortcuts": [
    { "name": "Card\u00e1pio", "url": "/", "description": "Ver card\u00e1pio" },
    { "name": "Meus pedidos", "url": "/conta.html", "description": "Acompanhar pedidos" }
  ]
}
'@

Write-File "public\manifest.json" $manifest
Write-Host "  OK  manifest.json" -ForegroundColor Green

# ============================================================
# 4. Footer.js (logo + dados reais)
# ============================================================
Write-Host "=== 4. footer.js ===" -ForegroundColor Cyan

$footerJs = @'
(function() {
  document.addEventListener('DOMContentLoaded', () => {
    if (!document.body.hasAttribute('data-with-footer')) return;
    const footer = document.createElement('footer');
    footer.className = 'site-footer';
    footer.innerHTML =
      '<div class="container">' +
      '<div class="footer-grid">' +
      '<div class="footer-col">' +
      '<a href="/" class="logo" aria-label="Doce Gula Gourmet">' +
      '__HAT__' +
      '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span>' +
      '</a>' +
      '<p>Lanches, pizzas, doces e bebidas artesanais. Irresist\u00edvel do come\u00e7o ao fim.</p></div>' +
      '<div class="footer-col"><h3>Hor\u00e1rio</h3><p>Seg a Sex: 18h \u00e0s 23h30<br>S\u00e1b e Dom: 12h \u00e0s 23h30</p></div>' +
      '<div class="footer-col"><h3>Contato</h3><p>Rua Das Rosas, Lote 05 Q 22 - Bela Vista<br>Fazenda Rio Grande/PR</p><a href="https://wa.me/5532999154111" target="_blank" rel="noopener">WhatsApp: (32) 99915-4111</a></div>' +
      '<div class="footer-col"><h3>Redes</h3><div class="footer-social"><a href="https://instagram.com/docegula.gourmet" target="_blank" rel="noopener" aria-label="Instagram">IG</a><a href="https://wa.me/5532999154111" target="_blank" rel="noopener" aria-label="WhatsApp">WA</a></div><p style="margin-top:.75rem">Pix \u00b7 Dinheiro \u00b7 Cart\u00e3o na entrega</p></div>' +
      '</div>' +
      '<div class="footer-bottom"><span>&copy; ' + new Date().getFullYear() + ' Doce Gula Gourmet \u00b7 Feito com carinho</span><a href="/admin/login.html" class="footer-admin">\u00c1rea do administrador</a></div>' +
      '</div>';
    document.body.appendChild(footer);
  });
})();
'@
$footerJs = $footerJs.Replace('__HAT__', $hat)
Write-File "public\js\footer.js" $footerJs
Write-Host "  OK  public/js/footer.js" -ForegroundColor Green

# ============================================================
# 5. Sidebar do admin (admin-common.js)
# ============================================================
Write-Host "=== 5. Sidebar admin ===" -ForegroundColor Cyan

$ac = Read-File "public\js\admin-common.js"
$oldSide = '<div class="sidebar-logo">Doce Gula <span>admin</span></div>'
$newSide = '<div class="sidebar-logo">' + $hat + '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span><span class="admin-tag">admin</span></div>'
if ($ac.Contains($oldSide)) {
  $ac = $ac.Replace($oldSide, $newSide)
  Write-File "public\js\admin-common.js" $ac
  Write-Host "  OK  sidebar com logo" -ForegroundColor Green
} else { Write-Host "  OK  sidebar ja atualizada" -ForegroundColor DarkGray }

# ============================================================
# 6. Loop: todas as paginas HTML
# ============================================================
Write-Host "=== 6. Atualizando paginas HTML ===" -ForegroundColor Cyan

$total = 0
$cssLink = '<link rel="stylesheet" href="/css/logo.css">'
Get-ChildItem -Path "public" -Recurse -File -Filter *.html | ForEach-Object {
  $c = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
  $orig = $c

  # CSS da logo
  if ($c -notmatch 'logo\.css') {
    if ($c.Contains('<link rel="stylesheet" href="/css/style.css">')) {
      $c = $c.Replace('<link rel="stylesheet" href="/css/style.css">', '<link rel="stylesheet" href="/css/style.css">' + "`n  " + $cssLink)
    } elseif ($c.Contains('<link rel="stylesheet" href="/css/admin.css">')) {
      $c = $c.Replace('<link rel="stylesheet" href="/css/admin.css">', '<link rel="stylesheet" href="/css/admin.css">' + "`n  " + $cssLink)
    } elseif ($c.Contains('<link rel="stylesheet" href="/css/cozinha.css">')) {
      $c = $c.Replace('<link rel="stylesheet" href="/css/cozinha.css">', '<link rel="stylesheet" href="/css/cozinha.css">' + "`n  " + $cssLink)
    }
  }

  # Fonte Pacifico
  if ($c -notmatch 'Pacifico') {
    $c = $c.Replace('family=Inter:wght@400;500;600;700&display=swap', 'family=Inter:wght@400;500;600;700&family=Pacifico&display=swap')
  }

  # Lockup no anchor .logo
  $c = [regex]::Replace($c, '(<a[^>]*class="logo"[^>]*>)\s*Doce Gula\s*(</a>)', ('${1}' + $lockup + '${2}'))
  $c = $c.Replace('aria-label="Doce Gula - Inicio"', 'aria-label="Doce Gula Gourmet - Inicio"')

  # Titulos
  $c = $c.Replace(' - Doce Gula Admin</title>', ' - Doce Gula Gourmet | Admin</title>')
  $c = [regex]::Replace($c, '<title>([^<]*?)Doce Gula(?! Gourmet)([^<]*?)</title>', '<title>${1}Doce Gula Gourmet${2}</title>')
  $c = $c.Replace('content="Doce Gula - Lanches', 'content="Doce Gula Gourmet - Lanches')

  if ($c -ne $orig) {
    [System.IO.File]::WriteAllText($_.FullName, $c, $utf8)
    $total++
  }
}
Write-Host "  OK  $total paginas atualizadas" -ForegroundColor Green

# ============================================================
# 7. Login admin + modo cozinha
# ============================================================
Write-Host "=== 7. Login admin + cozinha ===" -ForegroundColor Cyan

$loginPath = "public\admin\login.html"
$c = Read-File $loginPath
if ($c -notmatch 'logo-lockup') {
  $oldLogin = '<div class="login-logo">Doce Gula <span>admin</span></div>'
  $newLogin = '<div class="login-logo"><span class="logo-lockup">' + $hat + '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span></span><span class="admin-tag">Acesso administrativo</span></div>'
  if ($c.Contains($oldLogin)) {
    $c = $c.Replace($oldLogin, $newLogin)
    Write-File $loginPath $c
    Write-Host "  OK  login admin" -ForegroundColor Green
  }
} else { Write-Host "  OK  login ja atualizado" -ForegroundColor DarkGray }

$cozPath = "public\admin\cozinha.html"
$c = Read-File $cozPath
if ($c -notmatch 'cz-logo-lockup') {
  $oldH1 = '<h1>Doce Gula <span>cozinha</span></h1>'
  $newH1 = '<h1 class="cz-logo-lockup">' + $hat + '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span><span class="cz-tag">cozinha</span></h1>'
  if ($c.Contains($oldH1)) {
    $c = $c.Replace($oldH1, $newH1)
    Write-File $cozPath $c
    Write-Host "  OK  modo cozinha" -ForegroundColor Green
  }
} else { Write-Host "  OK  cozinha ja atualizada" -ForegroundColor DarkGray }

# ============================================================
# 8. Emails + SW + smoke test
# ============================================================
Write-Host "=== 8. Emails + SW + testes ===" -ForegroundColor Cyan

$mPath = "src\utils\mailer.js"
$m = Read-File $mPath
if ($m -notmatch 'Doce Gula Gourmet') {
  $m = $m.Replace('>Doce Gula</h1>', '>Doce Gula Gourmet</h1>')
  $m = $m.Replace("rodape || 'Doce Gula - Lanches e Doces Artesanais'", "rodape || 'Doce Gula Gourmet \u2014 Irresist\u00edvel do come\u00e7o ao fim'")
  Write-File $mPath $m
  Write-Host "  OK  mailer.js (assinatura Gourmet)" -ForegroundColor Green
}

$swPath = "public\sw.js"
$sw = Read-File $swPath
if ($sw -notmatch 'logo\.css') {
  $sw = $sw.Replace("'/css/style.css',", "'/css/style.css',`n  '/css/logo.css',")
  Write-File $swPath $sw
  Write-Host "  OK  sw.js (precache logo.css)" -ForegroundColor Green
}

# Smoke test: escopo no header (footer tambem tem .logo agora)
$smPath = "tests\smoke.spec.js"
$sm = Read-File $smPath
if ($sm.Contains("page.locator('.logo')")) {
  $sm = $sm.Replace("page.locator('.logo')", "page.locator('.site-header .logo')")
  Write-File $smPath $sm
  Write-Host "  OK  smoke.spec.js (seletor com escopo)" -ForegroundColor Green
}

# ============================================================
# 9. Testes da logo
# ============================================================
New-Item -ItemType Directory -Force -Path "tests" | Out-Null
$testJs = @'
import { test, expect } from '@playwright/test';

test.describe('Logo oficial Doce Gula Gourmet', () => {
  test('icone PWA com chapeu', async ({ request }) => {
    const r = await request.get('/icons/icon.svg');
    expect(r.ok()).toBeTruthy();
    const svg = await r.text();
    expect(svg).toContain('<svg');
    expect(svg).toContain('stroke="#FFF7EF"');
  });

  test('manifest com nome Gourmet', async ({ request }) => {
    const r = await request.get('/manifest.json');
    expect(r.ok()).toBeTruthy();
    const m = await r.json();
    expect(m.name).toContain('Doce Gula Gourmet');
  });

  test('home: header com chapeu + nome + gourmet', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.site-header .logo .logo-hat')).toBeVisible();
    await expect(page.locator('.site-header .logo .logo-nome')).toHaveText('Doce Gula');
    await expect(page.locator('.site-header .logo .logo-sub')).toHaveText('Gourmet');
  });

  test('footer com logo Gourmet', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.site-footer .logo-nome', { timeout: 5000 });
    await expect(page.locator('.site-footer .logo-nome').first()).toHaveText('Doce Gula');
    await expect(page.locator('.site-footer .logo-sub').first()).toHaveText('Gourmet');
  });

  test('pagina de login admin tem o lockup', async ({ request }) => {
    const r = await request.get('/admin/login.html');
    const html = await r.text();
    expect(html).toContain('logo-lockup');
    expect(html).toContain('logo-hat');
  });
});

test.describe('Logo no admin (com storageState)', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar do admin com logo Gourmet', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-logo .logo-hat')).toBeVisible();
    await expect(page.locator('.sidebar-logo .logo-nome')).toHaveText('Doce Gula');
    await expect(page.locator('.sidebar-logo .logo-sub')).toHaveText('Gourmet');
  });
});
'@
Write-File "tests\api-logo.spec.js" $testJs
Write-Host "  OK  tests/api-logo.spec.js (+6 testes)" -ForegroundColor Green

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "LOGO OFICIAL APLICADA!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+Shift+R no navegador (nao precisa reiniciar o servidor)" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 96 passed)" -ForegroundColor Yellow