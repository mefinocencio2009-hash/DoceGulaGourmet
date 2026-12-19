# setup-seguranca-1.ps1 - Backend security + test updates
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }
function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

Write-Host "=== 1. rateLimit.js (bypass so em dev/test) ===" -ForegroundColor Cyan
New-File "src\middleware\rateLimit.js" @'
import rateLimit from 'express-rate-limit';

export const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 300,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  message: { erro: 'Muitas requisicoes. Tente novamente em alguns minutos.' }
});

// Bypass do authLimiter so funciona fora de producao
export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: process.env.NODE_ENV === 'production' ? 30 : 500,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  skip: (req) => process.env.NODE_ENV !== 'production' && req.headers['x-test-bypass'] === 'docegula-playwright',
  message: { erro: 'Muitas tentativas. Aguarde 15 minutos.' }
});
'@

Write-Host "=== 2. jwt.js (validacao de JWT_SECRET) ===" -ForegroundColor Cyan
$jwtPath = "src\utils\jwt.js"
$jwt = Read-File $jwtPath
if ($jwt -notmatch 'pelo menos 32') {
    $old = "if (!SECRET) throw new Error('JWT_SECRET nao definido no .env');"
    $new = "if (!SECRET) throw new Error('JWT_SECRET nao definido no .env');
if (process.env.NODE_ENV === 'production' && SECRET.length < 32) {
  throw new Error('JWT_SECRET deve ter pelo menos 32 caracteres em producao');
}"
    if ($jwt.Contains($old)) {
        $jwt = $jwt.Replace($old, $new)
        Write-File $jwtPath $jwt
        Write-Host "  OK" -ForegroundColor Green
    } else { Write-Host "  AVISO: padrao nao bateu" -ForegroundColor Yellow }
}

Write-Host "=== 3. server.js (HSTS + trust proxy condicional) ===" -ForegroundColor Cyan
$srvPath = "src\server.js"
$srv = Read-File $srvPath
if ($srv -notmatch 'strictTransportSecurity') {
    $srv = $srv.Replace(
        "app.set('trust proxy', 1);",
        "if (process.env.NODE_ENV === 'production') app.set('trust proxy', 1);"
    )
    $oldHelmet = "app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: [`"'self'`"],
      scriptSrc: [`"'self'`", `"'unsafe-inline'`", 'https://cdn.jsdelivr.net'],
      scriptSrcAttr: [`"'unsafe-inline'`"],
      styleSrc: [`"'self'`", `"'unsafe-inline'`", 'fonts.googleapis.com'],
      fontSrc: [`"'self'`", 'fonts.gstatic.com'],
      imgSrc: [`"'self'`", 'data:', 'https:'],
      objectSrc: [`"'none'`"],
      frameAncestors: [`"'none'`"]
    }
  }
}));"
    $newHelmet = "app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: [`"'self'`"],
      scriptSrc: [`"'self'`", `"'unsafe-inline'`", 'https://cdn.jsdelivr.net'],
      scriptSrcAttr: [`"'unsafe-inline'`"],
      styleSrc: [`"'self'`", `"'unsafe-inline'`", 'fonts.googleapis.com'],
      fontSrc: [`"'self'`", 'fonts.gstatic.com'],
      imgSrc: [`"'self'`", 'data:', 'https:'],
      objectSrc: [`"'none'`"],
      frameAncestors: [`"'none'`"]
    }
  },
  strictTransportSecurity: process.env.NODE_ENV === 'production'
    ? { maxAge: 15552000, includeSubDomains: true, preload: false }
    : false
}));"
    if ($srv.Contains($oldHelmet)) {
        $srv = $srv.Replace($oldHelmet, $newHelmet)
        Write-File $srvPath $srv
        Write-Host "  OK" -ForegroundColor Green
    } else {
        Write-Host "  AVISO: bloco helmet nao bateu - aplicando via regex" -ForegroundColor Yellow
        $srv = [regex]::Replace($srv, "app\.use\(helmet\(\{.*?\}\)\);", $newHelmet, [System.Text.RegularExpressions.RegexOptions]::Singleline)
        Write-File $srvPath $srv
        Write-Host "  OK (via regex)" -ForegroundColor Green
    }
}

Write-Host "=== 4. authController.js (rotacao de refresh + trocar email) ===" -ForegroundColor Cyan
$acPath = "src\controllers\authController.js"
$ac = Read-File $acPath

# 4a. Rotacionar refresh
if ($ac -notmatch 'Rotate: revoke old') {
    $oldRefresh = @'
export function refresh(req, res) {
  const { refresh_token } = req.body || {};
  if (!refresh_token) return res.status(400).json({ erro: 'refresh_token obrigatorio' });
  const row = verificarRefreshToken(refresh_token);
  if (!row) return res.status(401).json({ erro: 'Refresh token invalido ou expirado' });
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(row.user_id);
  if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  return res.json({
    token,
    user: {
      id: user.id, nome: user.nome, email: user.email,
      telefone: user.telefone, role: user.role,
      email_verificado: user.email_verificado === 1 || user.email_verificado === true
    }
  });
}
'@
    $newRefresh = @'
export function refresh(req, res) {
  const { refresh_token } = req.body || {};
  if (!refresh_token) return res.status(400).json({ erro: 'refresh_token obrigatorio' });
  const row = verificarRefreshToken(refresh_token);
  if (!row) return res.status(401).json({ erro: 'Refresh token invalido ou expirado' });
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(row.user_id);
  if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });

  // Rotate: revoke old, issue new (single-use refresh token)
  revogarRefreshToken(refresh_token);
  const { token: novo_refresh } = gerarRefreshToken(user.id);
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  return res.json({
    token,
    refresh_token: novo_refresh,
    user: {
      id: user.id, nome: user.nome, email: user.email,
      telefone: user.telefone, role: user.role,
      email_verificado: user.email_verificado === 1 || user.email_verificado === true
    }
  });
}
'@
    if ($ac.Contains($oldRefresh)) {
        $ac = $ac.Replace($oldRefresh, $newRefresh)
        Write-Host "  OK refresh rotation" -ForegroundColor Green
    } else {
        Write-Host "  AVISO: refresh nao bateu (regex)" -ForegroundColor Yellow
        $ac = [regex]::Replace($ac, 'export function refresh\(req, res\) \{.*?\r?\n\}', $newRefresh, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    }
}

# 4b. Adicionar trocarEmail no fim
if ($ac -notmatch 'trocarEmail') {
    $ac = $ac + @'

export async function trocarEmail(req, res, next) {
  try {
    const { senha_atual, email_novo } = req.body || {};
    if (!senha_atual || !email_novo) return res.status(400).json({ erro: 'Senha e email sao obrigatorios' });
    if (!EMAIL_REGEX.test(email_novo)) return res.status(400).json({ erro: 'Email invalido' });

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });

    const ok = await verifyPassword(senha_atual, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Senha incorreta' });

    const emailNorm = email_novo.toLowerCase().trim();
    if (emailNorm === user.email) return res.status(400).json({ erro: 'Novo email deve ser diferente do atual' });

    const existe = db.prepare('SELECT id FROM users WHERE email = ? AND id <> ?').get(emailNorm, user.id);
    if (existe) return res.status(409).json({ erro: 'Este email ja esta em uso' });

    db.prepare('UPDATE users SET email = ?, email_verificado = 1, email_token = NULL, reset_token = NULL, reset_expira_em = NULL WHERE id = ?').run(emailNorm, user.id);
    revogarTodosDoUsuario(user.id);
    return res.json({ ok: true, email: emailNorm, mensagem: 'Email alterado. Faca login novamente.' });
  } catch (err) { next(err); }
}
'@
    Write-Host "  OK trocarEmail adicionado" -ForegroundColor Green
}
Write-File $acPath $ac

Write-Host "=== 5. routes/auth.js (rota PATCH /email) ===" -ForegroundColor Cyan
$rtPath = "src\routes\auth.js"
$rt = Read-File $rtPath
if ($rt -notmatch 'trocarEmail') {
    $rt = $rt.Replace(
        "registrar, login, refresh, logout, me, trocarSenha,",
        "registrar, login, refresh, logout, me, trocarSenha, trocarEmail,"
    )
    $rt = $rt.Replace(
        "router.patch('/senha', autenticar, trocarSenha);",
        "router.patch('/senha', autenticar, trocarSenha);`nrouter.patch('/email', autenticar, trocarEmail);"
    )
    Write-File $rtPath $rt
    Write-Host "  OK" -ForegroundColor Green
}

Write-Host "=== 6. orderController.js (email verificado + limites) ===" -ForegroundColor Cyan
$ocPath = "src\controllers\orderController.js"
$oc = Read-File $ocPath

# 6a. Check email no criar
if ($oc -notmatch 'EMAIL_NOT_VERIFIED') {
    $oldCriar = @'
export function criar(req, res, next) {
  try { res.status(201).json({ pedido: buscarCompleto(criarPedidoTx(req.user.id, req.body || {})) }); }
  catch (err) { if (err.status) return res.status(err.status).json({ erro: err.message }); next(err); }
}
'@
    $newCriar = @'
export function criar(req, res, next) {
  try {
    const user = db.prepare('SELECT role, email_verificado FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });
    if (user.role !== 'admin' && !user.email_verificado) {
      return res.status(403).json({
        erro: 'Confirme seu email antes de fazer pedidos. Verifique sua caixa de entrada ou reenvie o link.',
        code: 'EMAIL_NOT_VERIFIED'
      });
    }
    res.status(201).json({ pedido: buscarCompleto(criarPedidoTx(req.user.id, req.body || {})) });
  } catch (err) {
    if (err.status) return res.status(err.status).json({ erro: err.message });
    next(err);
  }
}
'@
    if ($oc.Contains($oldCriar)) {
        $oc = $oc.Replace($oldCriar, $newCriar)
        Write-Host "  OK email check" -ForegroundColor Green
    } else {
        Write-Host "  AVISO: criar nao bateu (regex)" -ForegroundColor Yellow
        $oc = [regex]::Replace($oc, 'export function criar\(req, res, next\) \{.*?\r?\n\}', $newCriar, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    }
}

# 6b. Limite de itens
if ($oc -notmatch 'Maximo de 50 itens') {
    $oldLim = "if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };"
    $newLim = "if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  if (itens.length > 50) throw { status: 400, message: 'Maximo de 50 itens por pedido' };"
    if ($oc.Contains($oldLim)) {
        $oc = $oc.Replace($oldLim, $newLim)
        Write-Host "  OK limite de itens" -ForegroundColor Green
    }
}

# 6c. Limite de addons por item
if ($oc -notmatch 'Maximo de 20 adicionais') {
    $oldAd = "const addonIds = Array.isArray(item.addons) ? item.addons : [];"
    $newAd = "const addonIds = Array.isArray(item.addons) ? item.addons : [];
    if (addonIds.length > 20) throw { status: 400, message: 'Maximo de 20 adicionais por item' };"
    if ($oc.Contains($oldAd)) {
        $oc = $oc.Replace($oldAd, $newAd)
        Write-Host "  OK limite de adicionais" -ForegroundColor Green
    }
}

# 6d. Limite de observacao
if ($oc -notmatch 'Observacao muito longa') {
    $oldObs = "const precoUnit = produto.preco + addonTotal;"
    $newObs = "if (item.observacao && String(item.observacao).length > 300) throw { status: 400, message: 'Observacao do item muito longa (max 300)' };
    const precoUnit = produto.preco + addonTotal;"
    if ($oc.Contains($oldObs)) {
        $oc = $oc.Replace($oldObs, $newObs)
        Write-Host "  OK limite de obs do item" -ForegroundColor Green
    }
    $oldObsG = "const taxa = tipo_entrega === 'entrega' ? TAXA_ENTREGA : 0;"
    $newObsG = "if (observacao && String(observacao).length > 500) throw { status: 400, message: 'Observacao do pedido muito longa (max 500)' };
  const taxa = tipo_entrega === 'entrega' ? TAXA_ENTREGA : 0;"
    if ($oc.Contains($oldObsG)) {
        $oc = $oc.Replace($oldObsG, $newObsG)
        Write-Host "  OK limite de obs do pedido" -ForegroundColor Green
    }
}

Write-File $ocPath $oc

Write-Host "=== 7. Backup script ===" -ForegroundColor Cyan
New-File "scripts\backup-db.js" @'
import 'dotenv/config';
import { copyFileSync, mkdirSync, existsSync, statSync, readdirSync, unlinkSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const dbPath = process.env.DB_PATH || join(__dirname, '..', 'database', 'docegula.db');
const backupDir = join(__dirname, '..', 'backups');

if (!existsSync(dbPath)) { console.error('DB nao existe:', dbPath); process.exit(1); }
if (!existsSync(backupDir)) mkdirSync(backupDir, { recursive: true });

const ts = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
const backupPath = join(backupDir, 'docegula-' + ts + '.db');
copyFileSync(dbPath, backupPath);

[dbPath + '-wal', dbPath + '-shm'].forEach(f => {
  if (existsSync(f)) {
    const suffix = f.substring(f.lastIndexOf('-'));
    try { copyFileSync(f, backupPath + suffix); } catch (e) {}
  }
});

const MAX_AGE_DAYS = 30;
const now = Date.now();
let removed = 0;
try {
  for (const f of readdirSync(backupDir)) {
    const full = join(backupDir, f);
    if (f.startsWith('docegula-') && (now - statSync(full).mtimeMs) > MAX_AGE_DAYS * 24 * 3600 * 1000) {
      unlinkSync(full);
      removed++;
    }
  }
} catch (e) {}

console.log('OK  backup criado:', backupPath);
console.log('    tamanho:', (statSync(backupPath).size / 1024).toFixed(1) + ' KB');
if (removed > 0) console.log('    backups antigos removidos (30d+):', removed);
'@

$pkgPath = "package.json"
$pkg = Read-File $pkgPath
if ($pkg -notmatch '"backup"') {
    $insert = [Environment]::NewLine + '    "backup": "node scripts/backup-db.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    Write-File $pkgPath $pkg
    Write-Host "  OK package.json (backup)" -ForegroundColor Green
}

Write-Host "=== 8. api.js + admin-common.js (salvar refresh rotacionado) ===" -ForegroundColor Cyan

$apiPath = "public\js\api.js"
$api = Read-File $apiPath
if ($api -notmatch 'data\.refresh_token\) setRefreshToken') {
    $api = $api.Replace(
        "setToken(data.token);`n      if (data.user) setUsuario(data.user);",
        "setToken(data.token);`n      if (data.refresh_token) setRefreshToken(data.refresh_token);`n      if (data.user) setUsuario(data.user);"
    )
    Write-File $apiPath $api
    Write-Host "  OK api.js" -ForegroundColor Green
}

$acJsPath = "public\js\admin-common.js"
$acJs = Read-File $acJsPath
if ($acJs -notmatch 'localStorage\.setItem\(.refresh_token., data\.refresh_token\)') {
    $acJs = $acJs.Replace(
        "localStorage.setItem('token', data.token);`n      if (data.user) localStorage.setItem('usuario', JSON.stringify(data.user));",
        "localStorage.setItem('token', data.token);`n      if (data.refresh_token) localStorage.setItem('refresh_token', data.refresh_token);`n      if (data.user) localStorage.setItem('usuario', JSON.stringify(data.user));"
    )
    Write-File $acJsPath $acJs
    Write-Host "  OK admin-common.js" -ForegroundColor Green
}

Write-Host "=== 9. Patch dos testes existentes (verificar email apos register) ===" -ForegroundColor Cyan

$padrao = '((?:const|let|var)?\s*\w+)\s*=\s*\(await reg\.json\(\)\)\.token;'
$subst  = "const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); `$1 = _rd.token;"

$testFiles = @('tests\api-7b.spec.js', 'tests\api-fase1a.spec.js', 'tests\api-fase1b.spec.js', 'tests\api-adicionais.spec.js')
foreach ($tf in $testFiles) {
    $fp = Join-Path (Get-Location) $tf
    if (-not (Test-Path $fp)) { Write-Host "  SKIP $tf (nao existe)" -ForegroundColor Yellow; continue }
    $c = [System.IO.File]::ReadAllText($fp, [System.Text.Encoding]::UTF8)
    $matches = ([regex]::Matches($c, $padrao)).Count
    if ($matches -gt 0) {
        $c = [regex]::Replace($c, $padrao, $subst)
        [System.IO.File]::WriteAllText($fp, $c, $utf8)
        Write-Host "  OK $tf ($matches ocorrencia(s) atualizada(s))" -ForegroundColor Green
    } else {
        Write-Host "  SKIP $tf (nenhuma ocorrencia do padrao)" -ForegroundColor DarkGray
    }
}

Write-Host "=== 10. Testes de seguranca novos ===" -ForegroundColor Cyan
New-File "tests\api-security.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Verificacao de email obrigatoria', () => {
  test('cliente sem verificar nao pode criar pedido (403)', async ({ request }) => {
    const email = 'unverif-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Unverif', email, senha: 'senha123' } });
    const { token, user } = await reg.json();
    expect(user.email_verificado).toBe(false);

    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + token },
      data: { itens: [{ produto_id: 1, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(403);
    const data = await r.json();
    expect(data.code).toBe('EMAIL_NOT_VERIFIED');
  });

  test('apos verificar email, pedido funciona', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'VerifOk ' + Date.now(), preco: 10, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const email = 'verifok-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'VerifOk', email, senha: 'senha123' } });
    const regData = await reg.json();
    await request.post('/api/auth/verificar-email', { data: { token: regData.debug_token } });

    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + regData.token },
      data: { itens: [{ produto_id: pid, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.ok()).toBeTruthy();
  });
});

test.describe('Rotacao de refresh token', () => {
  test('refresh emite novo e revoga antigo', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    const oldRefresh = login.refresh_token;

    const r1 = await request.post('/api/auth/refresh', { data: { refresh_token: oldRefresh } });
    expect(r1.ok()).toBeTruthy();
    const d1 = await r1.json();
    expect(d1.refresh_token).toBeTruthy();
    expect(d1.refresh_token).not.toBe(oldRefresh);

    // Old should now be invalid
    const r2 = await request.post('/api/auth/refresh', { data: { refresh_token: oldRefresh } });
    expect(r2.status()).toBe(401);
  });
});

test.describe('Limites de pedido', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'LimProd ' + Date.now(), preco: 5, estoque: 100 }
    });
    prodId = (await prod.json()).produto.id;
    const email = 'lim-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Lim', email, senha: 'senha123' } });
    const rd = await reg.json();
    await request.post('/api/auth/verificar-email', { data: { token: rd.debug_token } });
    clienteT = rd.token;
  });

  test('mais de 50 itens retorna 400', async ({ request }) => {
    const itens = Array.from({ length: 51 }, () => ({ produto_id: prodId, quantidade: 1 }));
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens, tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(400);
    expect((await r.json()).erro).toContain('50');
  });

  test('observacao de item >300 chars retorna 400', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1, observacao: 'x'.repeat(301) }],
        tipo_entrega: 'retirada', forma_pagamento: 'pix'
      }
    });
    expect(r.status()).toBe(400);
  });
});

test.describe('Trocar email (admin)', () => {
  test('exige senha atual', async ({ request }) => {
    const t = await adminToken(request);
    const r = await request.patch('/api/auth/email', {
      headers: { Authorization: 'Bearer ' + t },
      data: { senha_atual: 'errada', email_novo: 'novo@test.com' }
    });
    expect(r.status()).toBe(401);
  });

  test('nao aceita email duplicado', async ({ request }) => {
    const t = await adminToken(request);
    const r = await request.patch('/api/auth/email', {
      headers: { Authorization: 'Bearer ' + t },
      data: { senha_atual: 'admin123', email_novo: 'admin@docegula.com' }
    });
    expect(r.status()).toBe(400);
  });

  test('sem token retorna 401', async ({ request }) => {
    const r = await request.patch('/api/auth/email', {
      data: { senha_atual: 'admin123', email_novo: 'x@y.com' }
    });
    expect(r.status()).toBe(401);
  });
});
'@

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "SEGURANCA - PARTE 1 (backend) aplicada!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 111 passed = 104 + 7)" -ForegroundColor Yellow
Write-Host ""
Write-Host "Se algo falhar em teste de pedido:" -ForegroundColor Yellow
Write-Host "  - Pode ser que o cliente de teste nao foi verificado" -ForegroundColor White
Write-Host "  - Me manda o nome do teste + erro" -ForegroundColor White