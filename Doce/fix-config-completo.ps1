# fix-config-completo.ps1 - Corrige acentos + debug do sidebar
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$cc = [char]0x00E7   # ç
$ot = [char]0x00F5   # õ
$oa = [char]0x00F3   # ó
$aa = [char]0x00E1   # á
$at = [char]0x00E3   # ã
$ea = [char]0x00E9   # é
$ec = [char]0x00EA   # ê
$iA = [char]0x00ED   # í
$uA = [char]0x00FA   # ú

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

Write-Host ""
Write-Host "=== 1. Corrigindo acentos em configuracoes.html ===" -ForegroundColor Cyan

$cfgHtmlPath = "public\admin\configuracoes.html"
$cfgHtml = Read-File $cfgHtmlPath

# Corrige Configuraçes -> Configurações (com ç e õ)
$cfgHtml = $cfgHtml -replace 'Configura' + $cc + 'es', "Configura${cc}${ot}es"
# Corrige S numeros -> Só números
$cfgHtml = $cfgHtml -replace '\(S numeros', "(S${oa} n${uA}meros"
# Corrige endereco visivel
$cfgHtml = $cfgHtml -replace 'Endere' + $cc + 'o da loja', "Endere${cc}o da loja"
# Corrige "secao Sobre" -> seção Sobre
$cfgHtml = $cfgHtml -replace 'secao Sobre', "se${cc}${at}o Sobre"
# Corrige "Promocao" -> Promoção (titulo visivel)
$cfgHtml = $cfgHtml -replace 'Promocao do dia</h3>', "Promo${cc}${at}o do dia</h3>"
$cfgHtml = $cfgHtml -replace 'Titulo do banner', "T${iA}tulo do banner"
$cfgHtml = $cfgHtml -replace 'Subtitulo <', "Subt${iA}tulo <"
$cfgHtml = $cfgHtml -replace 'Historia da loja', "Hist${oa}ria da loja"
$cfgHtml = $cfgHtml -replace 'Salvar configuracoes', "Salvar configura${cc}${ot}es"
# Corrige "Ajustes gerais da loja" -> mantem
# Corrige "historia" no placeholder
$cfgHtml = $cfgHtml -replace 'Conte a historia', "Conte a hist${oa}ria"

Write-File $cfgHtmlPath $cfgHtml
Write-Host "  OK  configuracoes.html corrigido" -ForegroundColor Green

Write-Host ""
Write-Host "=== 2. Reforcando renderSidebar com try/catch ===" -ForegroundColor Cyan

$acPath = "public\js\admin-common.js"
$ac = Read-File $acPath

if ($ac -notmatch 'renderSidebar DEBUG') {
    $oldStart = "function renderSidebar(ativo) {"
    $newStart = @"
function renderSidebar(ativo) {
  try { console.log('[renderSidebar] ativo=' + ativo); } catch(e) {}
  var _el = document.getElementById('sidebar');
  if (!_el) { console.error('[renderSidebar] ERRO: #sidebar nao existe no HTML'); return; }
"@
    if ($ac.Contains($oldStart)) {
        $ac = $ac.Replace($oldStart, $newStart)
        # Remove declaracao duplicada do el que vem depois
        $ac = $ac -replace "(const el = document\.getElementById\('sidebar'\);\s*\n\s*if \(!el\) return;\s*\n)", ""
        Write-File $acPath $ac
        Write-Host "  OK  renderSidebar com debug + early return" -ForegroundColor Green
    } else {
        Write-Host "  SKIP (padrao nao encontrado)" -ForegroundColor Yellow
    }
} else {
    Write-Host "  OK  (ja tem debug)" -ForegroundColor Green
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra F12 (Console) no navegador" -ForegroundColor Yellow
Write-Host "  3) Va em /admin/configuracoes.html com Ctrl+Shift+R" -ForegroundColor Yellow
Write-Host "  4) Me manda o que aparecer no Console" -ForegroundColor Yellow