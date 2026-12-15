# fix-config-url.ps1 - Corrige URL e label de Configuracoes
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$cc = [char]0x00E7   # ç
$ot = [char]0x00F5   # õ
$labelCerto = "Configura${cc}${ot}es"   # Configurações (correto)

Write-Host ""
Write-Host "Corrigindo URL e label..." -ForegroundColor Cyan

$corrigidos = 0
$files = Get-ChildItem -Path "public" -Recurse -File -Include *.html,*.js

foreach ($f in $files) {
    $c = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    $original = $c

    # 1. Corrige qualquer URL "configura...html" (com ou sem acento, maiuscula ou minuscula)
    $c = $c -replace 'configura[^\s''/<>"]*\.html', 'configuracoes.html'

    # 2. Corrige o label "Configura..." dentro de aspas simples (so quando for label)
    $c = $c -replace "(label:\s*')Configura[^']*'", "`${1}${labelCerto}'"

    if ($c -ne $original) {
        [System.IO.File]::WriteAllText($f.FullName, $c, $utf8)
        Write-Host "  OK  $($f.FullName.Replace((Get-Location).Path + '\', ''))" -ForegroundColor Green
        $corrigidos++
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Arquivos corrigidos: $corrigidos" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

if ($corrigidos -gt 0) {
    Write-Host "Agora:" -ForegroundColor Yellow
    Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
    Write-Host "  2) Ctrl+Shift+R no navegador" -ForegroundColor Yellow
    Write-Host "  3) Clique em 'Configuracoes' na sidebar (URL deve ficar .../admin/configuracoes.html)" -ForegroundColor Yellow
} else {
    Write-Host "Nada foi alterado. Me manda o output do diagnostico acima." -ForegroundColor Yellow
}