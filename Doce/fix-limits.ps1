# fix-limits.ps1 - Aumenta rate limit em dev/test
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

Write-Host ""
Write-Host "=== 1. Verificar .env ===" -ForegroundColor Cyan

$envPath = Join-Path (Get-Location) ".env"
if (Test-Path $envPath) {
    $env = [System.IO.File]::ReadAllText($envPath, $utf8)
    if ($env -match 'NODE_ENV=production') {
        Write-Host "  WARN: NODE_ENV=production no .env - ajustando para development" -ForegroundColor Yellow
        $env = $env -replace 'NODE_ENV=production', 'NODE_ENV=development'
        [System.IO.File]::WriteAllText($envPath, $env, $utf8)
        Write-Host "  OK  .env ajustado" -ForegroundColor Green
    } else {
        Write-Host "  OK  NODE_ENV ja esta em dev" -ForegroundColor Green
    }
} else {
    Write-Host "  AVISO  .env nao encontrado" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "=== 2. Aumentar limites em dev ===" -ForegroundColor Cyan

$rlPath = Join-Path (Get-Location) "src\middleware\rateLimit.js"
$rl = [System.IO.File]::ReadAllText($rlPath, $utf8)

# globalLimiter: 300 -> 300 prod / 5000 dev
if ($rl -match 'export const globalLimiter = rateLimit\(\{[\s\S]{0,300}limit: 300,') {
    $rl = $rl -replace '(export const globalLimiter = rateLimit\(\{[\s\S]{0,300}limit: )300,', '${1}process.env.NODE_ENV === ''production'' ? 300 : 5000,'
    Write-Host "  OK  globalLimiter: 300 (prod) / 5000 (dev)" -ForegroundColor Green
} else {
    Write-Host "  SKIP  globalLimiter ja ajustado ou padrao diferente" -ForegroundColor DarkGray
}

# authLimiter: 500 -> 2000 em dev
if ($rl -match "limit: process\.env\.NODE_ENV === 'production' \? 30 : 500") {
    $rl = $rl.Replace(
        "limit: process.env.NODE_ENV === 'production' ? 30 : 500",
        "limit: process.env.NODE_ENV === 'production' ? 30 : 2000"
    )
    Write-Host "  OK  authLimiter: 30 (prod) / 2000 (dev)" -ForegroundColor Green
} else {
    Write-Host "  SKIP  authLimiter ja ajustado ou padrao diferente" -ForegroundColor DarkGray
}

[System.IO.File]::WriteAllText($rlPath, $rl, $utf8)

Write-Host ""
Write-Host "=== 3. Conferir resultado ===" -ForegroundColor Cyan
$rlAfter = [System.IO.File]::ReadAllText($rlPath, $utf8)
$gMatch = [regex]::Match($rlAfter, 'export const globalLimiter = rateLimit\(\{[\s\S]{0,300}limit: ([^,\n]+)')
$aMatch = [regex]::Match($rlAfter, 'export const authLimiter = rateLimit\(\{[\s\S]{0,300}limit: ([^,\n]+)')
Write-Host "  global: $($gMatch.Groups[1].Value)" -ForegroundColor White
Write-Host "  auth:   $($aMatch.Groups[1].Value)" -ForegroundColor White

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 111 passed)" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Cyan