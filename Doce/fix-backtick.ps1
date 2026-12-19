# fix-backtick.ps1 - Corrige escapes no setup-adicionais.ps1
$ErrorActionPreference = 'Stop'
$full = Join-Path (Get-Location) "setup-adicionais.ps1"
$content = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)

$count = ([regex]::Matches($content, '\\"')).Count

if ($count -eq 0) {
    Write-Host "AVISO: nenhuma ocorrencia de backslash+quote encontrada." -ForegroundColor Yellow
    Write-Host "O arquivo ja pode estar corrigido ou foi editado." -ForegroundColor Yellow
    exit 0
}

$content = $content.Replace('\"', '`"')
[System.IO.File]::WriteAllText($full, $content, [System.Text.UTF8Encoding]::new($false))

Write-Host "OK  $count ocorrencias de backslash+quote trocadas por backtick+quote" -ForegroundColor Green
Write-Host ""
Write-Host "Agora rode o setup novamente:" -ForegroundColor Yellow
Write-Host "  powershell -ExecutionPolicy Bypass -File .\setup-adicionais.ps1" -ForegroundColor Yellow