# fix-fase2b-banner.ps1 - Insere promo-banner no HTML + reforca carregarPromo
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

Write-Host ""
Write-Host "=== 1. Diagnostico do HTML ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$idx = Read-File $idxPath

$hasBanner = $idx -match 'id="promo-banner"'
$hasInner = $idx -match 'id="promo-inner"'
$hasTitulo = $idx -match 'id="promo-titulo"'
$hasSubtitulo = $idx -match 'id="promo-subtitulo"'
$hasMaisPedidos = $idx -match 'id="mais-pedidos"'

Write-Host "  promo-banner:   $hasBanner" -ForegroundColor $(if ($hasBanner) { "Green" } else { "Red" })
Write-Host "  promo-inner:    $hasInner" -ForegroundColor $(if ($hasInner) { "Green" } else { "Red" })
Write-Host "  promo-titulo:   $hasTitulo" -ForegroundColor $(if ($hasTitulo) { "Green" } else { "Red" })
Write-Host "  promo-subtitulo:$hasSubtitulo" -ForegroundColor $(if ($hasSubtitulo) { "Green" } else { "Red" })
Write-Host "  mais-pedidos:   $hasMaisPedidos" -ForegroundColor $(if ($hasMaisPedidos) { "Green" } else { "Red" })

Write-Host ""
Write-Host "=== 2. Inserindo promo-banner ===" -ForegroundColor Cyan

if ($hasBanner -and $hasInner -and $hasTitulo -and $hasSubtitulo) {
    Write-Host "  OK  Banner ja existe no HTML" -ForegroundColor Green
} else {
    $promoBlock = @'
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

'@
    # Tenta inserir antes de #mais-pedidos (o padrao mais comum)
    $marker = '<section id="mais-pedidos"'
    $pos = $idx.IndexOf($marker)
    if ($pos -lt 0) {
        # Fallback: antes do #cardapio
        $marker = '<section id="cardapio"'
        $pos = $idx.IndexOf($marker)
    }
    if ($pos -lt 0) {
        # Fallback 2: antes do #toast
        $marker = '<div id="toast"'
        $pos = $idx.IndexOf($marker)
    }
    if ($pos -lt 0) {
        # Fallback 3: antes do </body>
        $marker = '</body>'
        $pos = $idx.IndexOf($marker)
    }

    if ($pos -gt 0) {
        $idx = $idx.Substring(0, $pos) + $promoBlock + $idx.Substring($pos)
        Write-File $idxPath $idx
        Write-Host "  OK  promo-banner inserido antes de: $marker" -ForegroundColor Green
    } else {
        Write-Host "  ERRO  Nao encontrei ponto de insercao" -ForegroundColor Red
        exit 1
    }
}

Write-Host ""
Write-Host "=== 3. Reforcando carregarPromo ===" -ForegroundColor Cyan

$appJsPath = "public\js\app.js"
$appJs = Read-File $appJsPath

if ($appJs -notmatch 'carregarPromo\s*\(\s*\)\s*\{') {
    $appJs = $appJs + @'

async function carregarPromo() {
  try {
    const cfg = await getConfig();
    if (String(cfg.promo_ativo) !== '1') return;
    const banner = document.getElementById('promo-banner');
    const inner = document.getElementById('promo-inner');
    const titulo = document.getElementById('promo-titulo');
    const subtitulo = document.getElementById('promo-subtitulo');
    if (!banner || !inner) { console.warn('[promo] elementos faltando no HTML'); return; }
    if (titulo) titulo.textContent = cfg.promo_titulo || 'Promocao do dia';
    if (subtitulo) subtitulo.textContent = cfg.promo_subtitulo || '';
    if (cfg.promo_cor && cfg.promo_cor !== 'primaria') {
      inner.classList.add('cor-' + cfg.promo_cor);
    }
    banner.classList.remove('hidden');
  } catch (e) { console.warn('[promo] erro:', e); }
}
'@
    Write-File $appJsPath $appJs
    Write-Host "  OK  carregarPromo reforcado (com console.warn)" -ForegroundColor Green
} else {
    Write-Host "  OK  carregarPromo ja existe" -ForegroundColor Green
}

# Garante que carregarPromo e chamado no DOMContentLoaded
if ($appJs -notmatch 'carregarPromo\s*\(\s*\)\s*;' -or $appJs -notmatch "DOMContentLoaded.*carregarPromo") {
    # Procura o listener existente e injeta carregarPromo se nao estiver
    if ($appJs -notmatch 'carregarPromo\(\);') {
        $appJs = $appJs -replace "(document\.addEventListener\('DOMContentLoaded',\s*(?:async\s*)?\(\s*\)\s*=>\s*\{)", "`$1`n  carregarPromo();"
        Write-File $appJsPath $appJs
        Write-Host "  OK  carregarPromo adicionado ao DOMContentLoaded" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "=== 4. Diagnostico pos-fix ===" -ForegroundColor Cyan
$idx = Read-File $idxPath
Write-Host "  promo-banner no HTML: $($idx -match 'id="promo-banner"')" -ForegroundColor $(if ($idx -match 'id="promo-banner"') { "Green" } else { "Red" })

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test -- --grep 'promo'" -ForegroundColor Yellow
Write-Host "  3) Se passar, npm test completo (esperado: 78)" -ForegroundColor Yellow