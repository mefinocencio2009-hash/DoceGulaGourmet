# fix-cozinha-check.ps1 v2 - Substitui checkmark corrompido por \u2713
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$path = Join-Path (Get-Location) "public\js\admin-cozinha.js"
$c = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)

Write-Host ""
Write-Host "Antes:" -ForegroundColor Cyan
$antes = ($c -split "`n" | Select-String "cz-vazio-icone").Line
if ($antes) { Write-Host "  $antes" -ForegroundColor Yellow }

# Regex ASCII puro: pega tudo entre <div class="cz-vazio-icone"> e </div>
$pattern = '(<div class="cz-vazio-icone">)[^<]*(</div>)'
$c2 = $c -replace $pattern, '${1}\u2713${2}'

if ($c2 -eq $c) {
    Write-Host ""
    Write-Host "AVISO: o padrao nao foi encontrado." -ForegroundColor Yellow
    Write-Host "Rode isto pra ver como esta:" -ForegroundColor Yellow
    Write-Host '  Get-Content public\js\admin-cozinha.js | Select-String "cz-vazio-icone"' -ForegroundColor Yellow
} else {
    [System.IO.File]::WriteAllText($path, $c2, $utf8)
    Write-Host ""
    Write-Host "OK  admin-cozinha.js corrigido" -ForegroundColor Green
    Write-Host ""
    Write-Host "Depois:" -ForegroundColor Cyan
    $depois = ($c2 -split "`n" | Select-String "cz-vazio-icone").Line
    if ($depois) { Write-Host "  $depois" -ForegroundColor Green }
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "Agora:" -ForegroundColor Yellow
    Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
    Write-Host "  2) Ctrl+Shift+R em /admin/cozinha.html" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Cyan
}