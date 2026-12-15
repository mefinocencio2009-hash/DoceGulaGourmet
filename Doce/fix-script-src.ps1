# fix-script-src.ps1 - Corrige script src com acento no configuracoes.html
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$cc = [char]0x00E7   # ç
$ot = [char]0x00F5   # õ

Write-Host ""
Write-Host "=== Corrigindo script src no configuracoes.html ===" -ForegroundColor Cyan

$path = Join-Path (Get-Location) "public\admin\configuracoes.html"
$c = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)

Write-Host "Antes:" -ForegroundColor Cyan
($c -split "`n" | Select-String "admin-configura").Line | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }

# Substitui qualquer "admin-Configura*.js" (com ou sem acento, maiuscula ou minuscula) por "admin-configuracoes.js"
$c = $c -replace 'admin-[Cc]onfigura[^"''\s]*\.js', 'admin-configuracoes.js'

[System.IO.File]::WriteAllText($path, $c, $utf8)

Write-Host ""
Write-Host "Depois:" -ForegroundColor Cyan
($c -split "`n" | Select-String "admin-configura").Line | ForEach-Object { Write-Host "  $_" -ForegroundColor Green }

Write-Host ""
Write-Host "=== Verificando outras paginas com problema parecido ===" -ForegroundColor Cyan

$temProblema = $false
Get-ChildItem -Path "public\admin" -Recurse -File -Include *.html | ForEach-Object {
    $t = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
    if ($t -match 'src="[^"]*[çãáéíóúõÇÃÁÉÍÓÚÕ][^"]*\.js"') {
        Write-Host "  SUSPEITO: $($_.Name)" -ForegroundColor Red
        $temProblema = $true
    }
}
if (-not $temProblema) { Write-Host "  Nenhum outro arquivo com script src acentuado" -ForegroundColor Green }

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Ctrl+Shift+R em /admin/configuracoes.html" -ForegroundColor Yellow
Write-Host "  3) Sidebar deve aparecer" -ForegroundColor Yellow