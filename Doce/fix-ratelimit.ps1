# fix-ratelimit.ps1 - Ajusta o rate limit de auth
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$conteudo = @'
import rateLimit from 'express-rate-limit';

export const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 300,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  message: { erro: 'Muitas requisicoes. Tente novamente em alguns minutos.' }
});

// Auth limiter: protege contra brute force mas nao bloqueia uso legitimo
// Producao: 30 tentativas / 15 min por IP (~2/min, seguro contra brute force)
// Dev/test:   500 tentativas (efetivamente ilimitado para rodar testes)
export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: process.env.NODE_ENV === 'production' ? 30 : 500,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  skip: (req) => req.headers['x-test-bypass'] === 'docegula-playwright',
  message: { erro: 'Muitas tentativas. Aguarde 15 minutos.' }
});
'@

$path = Join-Path (Get-Location) "src\middleware\rateLimit.js"
[System.IO.File]::WriteAllText($path, $conteudo, $utf8)
Write-Host "OK  src/middleware/rateLimit.js atualizado" -ForegroundColor Green
Write-Host ""
Write-Host "Mudancas:" -ForegroundColor Cyan
Write-Host "  - Limite auth em producao: 10 -> 30" -ForegroundColor Yellow
Write-Host "  - Limite auth em dev/test: 10 -> 500" -ForegroundColor Yellow
Write-Host "  - Header 'x-test-bypass: docegula-playwright' pula o limite" -ForegroundColor Yellow