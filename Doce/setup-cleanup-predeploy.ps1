# setup-cleanup-predeploy.ps1 - Limpa dados de teste + prep deploy
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }

Write-Host ""
Write-Host "=== 1. Script de limpeza total ===" -ForegroundColor Cyan

New-File "scripts\clean-all-test-data.js" @'
import 'dotenv/config';
import db from '../src/config/db.js';

console.log('');
console.log('=== Limpando TODOS os dados de teste ===');

const antes = {
  users: db.prepare('SELECT COUNT(*) as t FROM users').get().t,
  products: db.prepare('SELECT COUNT(*) as t FROM products').get().t,
  categories: db.prepare('SELECT COUNT(*) as t FROM categories').get().t,
  orders: db.prepare('SELECT COUNT(*) as t FROM orders').get().t,
  coupons: db.prepare('SELECT COUNT(*) as t FROM coupons').get().t,
  zones: db.prepare('SELECT COUNT(*) as t FROM delivery_zones').get().t,
  addons: db.prepare('SELECT COUNT(*) as t FROM product_addons').get().t
};

console.log('');
console.log('Antes:');
console.log('  users:        ' + antes.users);
console.log('  products:     ' + antes.products);
console.log('  categories:   ' + antes.categories);
console.log('  orders:       ' + antes.orders);
console.log('  coupons:      ' + antes.coupons);
console.log('  zones:        ' + antes.zones);
console.log('  addons:       ' + antes.addons);

const tx = db.transaction(() => {
  db.prepare('DELETE FROM order_item_addons').run();
  db.prepare('DELETE FROM order_items').run();
  db.prepare('DELETE FROM orders').run();
  db.prepare('DELETE FROM loyalty_rewards').run();
  db.prepare('DELETE FROM product_addons').run();
  db.prepare('DELETE FROM products').run();
  db.prepare('DELETE FROM categories').run();
  db.prepare('DELETE FROM coupons').run();
  db.prepare('DELETE FROM delivery_zones').run();
  db.prepare('DELETE FROM addresses').run();
  db.prepare('DELETE FROM refresh_tokens').run();
  db.prepare("DELETE FROM users WHERE role <> 'admin'").run();
});
tx();

console.log('');
console.log('OK  Todos os dados de teste removidos');
console.log('    - pedidos, itens, adicionais de item');
console.log('    - cupons (todos, inclusive BEMVINDO10)');
console.log('    - bairros / zonas de entrega');
console.log('    - produtos, categorias, adicionais');
console.log('    - fidelidade, enderecos, refresh tokens');
console.log('    - usuarios cliente (admin preservado)');

const admins = db.prepare("SELECT id, nome, email FROM users WHERE role = 'admin'").all();
console.log('');
console.log('Admin preservado:');
for (const a of admins) console.log('  #' + a.id + ' ' + a.nome + ' <' + a.email + '>');

console.log('');
console.log('PROXIMO PASSO: npm run seed:cardapio   (recria o cardapio oficial)');
'@

Write-Host ""
Write-Host "=== 2. Pre-deploy check ===" -ForegroundColor Cyan

New-File "scripts\pre-deploy-check.js" @'
import 'dotenv/config';
import db from '../src/config/db.js';
import { existsSync, statSync } from 'node:fs';

console.log('');
console.log('=== CHECKLIST PRE-DEPLOY ===');

let problemas = 0;
let avisos = 0;

function ok(msg) { console.log('  OK      ' + msg); }
function warn(msg) { console.log('  AVISO   ' + msg); avisos++; }
function bad(msg) { console.log('  FALHA   ' + msg); problemas++; }

// 1. JWT_SECRET
const secret = process.env.JWT_SECRET || '';
if (!secret) bad('JWT_SECRET vazio');
else if (secret.length < 32) bad('JWT_SECRET tem ' + secret.length + ' chars (min 32)');
else if (secret.length < 64) warn('JWT_SECRET tem ' + secret.length + ' chars (recomendado 64+)');
else ok('JWT_SECRET forte (' + secret.length + ' chars)');

// 2. NODE_ENV
if (process.env.NODE_ENV === 'production') ok('NODE_ENV=production');
else warn('NODE_ENV=' + (process.env.NODE_ENV || 'development') + ' (mude para production no servidor)');

// 3. APP_URL
const appUrl = process.env.APP_URL || '';
if (!appUrl) warn('APP_URL nao definido (emails vao apontar para localhost)');
else if (appUrl.includes('localhost')) warn('APP_URL aponta para localhost (' + appUrl + ')');
else ok('APP_URL=' + appUrl);

// 4. SMTP
if (!process.env.SMTP_HOST) warn('SMTP_HOST nao definido (emails vao pro Ethereal, nao pro cliente)');
else ok('SMTP_HOST=' + process.env.SMTP_HOST);

// 5. Admin password
const admins = db.prepare("SELECT id, email FROM users WHERE role = 'admin'").all();
if (admins.length === 0) bad('Nenhum admin cadastrado');
else if (admins.length === 1) ok('1 admin: ' + admins[0].email);
else warn(admins.length + ' admins cadastrados');

// 6. Produtos de teste restantes?
const suspeitos = db.prepare(
  "SELECT nome FROM products WHERE nome LIKE '%Test%' OR nome LIKE '%Addon%' OR nome LIKE '%Min %' OR nome LIKE '%Fid %' OR nome LIKE '%Bairro%' OR nome LIKE '%Cozinha%' OR nome LIKE '%ProdA%' OR nome LIKE '%ProdB%'"
).all();
if (suspeitos.length > 0) {
  bad(suspeitos.length + ' produtos parecem de teste. Rode: npm run clean:all && npm run seed:cardapio');
  suspeitos.slice(0, 3).forEach(s => console.log('      Ex: ' + s.nome));
} else ok('Nenhum produto de teste no banco');

// 7. Usuarios de teste restantes?
const testUsers = db.prepare("SELECT COUNT(*) as t FROM users WHERE email LIKE '%@test.com' OR email LIKE '%@teste.com' OR email LIKE '%@example.com'").get().t;
if (testUsers > 0) bad(testUsers + ' usuarios de teste no banco. Rode: npm run clean:all');
else ok('Nenhum usuario de teste');

// 8. Pedidos de teste?
const ordersTotal = db.prepare('SELECT COUNT(*) as t FROM orders').get().t;
if (ordersTotal > 20) warn(ordersTotal + ' pedidos no banco (parecem de teste). Rode: npm run clean:all');
else ok(ordersTotal + ' pedidos no banco');

// 9. Categorias oficiais
const catsTotal = db.prepare('SELECT COUNT(*) as t FROM categories').get().t;
if (catsTotal >= 10) ok(catsTotal + ' categorias (parece o cardapio oficial)');
else warn(catsTotal + ' categorias (rode npm run seed:cardapio para recriar)');

// 10. Produtos oficiais
const prodTotal = db.prepare('SELECT COUNT(*) as t FROM products').get().t;
if (prodTotal >= 100) ok(prodTotal + ' produtos (cardapio oficial)');
else if (prodTotal === 0) bad('Nenhum produto no banco. Rode: npm run seed:cardapio');
else warn(prodTotal + ' produtos (esperado ~119 do cardapio oficial)');

// 11. Backup existe?
if (existsSync('./backups')) ok('Pasta backups/ existe');
else warn('Pasta backups/ nao existe (rode: npm run backup)');

// 12. DB size
if (existsSync('./database/docegula.db')) {
  const size = (statSync('./database/docegula.db').size / 1024).toFixed(1);
  ok('Banco: ' + size + ' KB');
} else bad('database/docegula.db nao existe');

console.log('');
console.log('========================================');
if (problemas === 0 && avisos === 0) {
  console.log('  TUDO PRONTO! Pode hospedar.');
} else if (problemas === 0) {
  console.log('  ' + avisos + ' aviso(s). Resolva idealmente antes de hospedar.');
} else {
  console.log('  ' + problemas + ' falha(s) critica(s) + ' + avisos + ' aviso(s).');
  console.log('  NAO HOSPEDE ainda. Resolva as FALHAS primeiro.');
}
console.log('========================================');
console.log('');
if (problemas > 0) process.exit(1);
'@

Write-Host ""
Write-Host "=== 3. .env.production.example ===" -ForegroundColor Cyan

New-File ".env.production.example" @'
# ============================================================
# CONFIGURACAO DE PRODUCAO - DOCE GULA GOURMET
# ============================================================
# Copie este arquivo para .env no servidor de producao e preencha os valores.
# NUNCA commite o .env real no git.

# Ambiente
NODE_ENV=production
PORT=3000

# URL publica (para links de email, redirects, etc)
# Ex: https://docegula.com.br ou https://docegula.up.railway.app
APP_URL=https://SEU-DOMINIO-AQUI

# JWT (gere com: node -e "console.log(require('crypto').randomBytes(64).toString('hex'))")
JWT_SECRET=cole-aqui-um-secret-de-64-bytes-em-hex
JWT_EXPIRES_IN=15m
REFRESH_TOKEN_EXPIRES_IN=7d

# Banco (SQLite - caminho relativo ao projeto)
DB_PATH=./database/docegula.db

# Taxa de entrega fixa (fallback quando o bairro nao tem taxa especifica)
TAXA_ENTREGA=5

# SMTP para envio de emails (verificacao de conta, recuperacao de senha)
# Opcao 1: Resend (recomendado, gratis 100/dia)
#   SMTP_HOST=smtp.resend.com
#   SMTP_PORT=587
#   SMTP_USER=resend
#   SMTP_PASS=re_xxxxxxxxxxxxxxxxxxx
#   SMTP_FROM="Doce Gula Gourmet <noreply@seudominio.com.br>"
#
# Opcao 2: Gmail com senha de app (menos confiavel, risco de bloqueio)
#   SMTP_HOST=smtp.gmail.com
#   SMTP_PORT=587
#   SMTP_USER=seu@gmail.com
#   SMTP_PASS=xxxx xxxx xxxx xxxx
#   SMTP_FROM="Doce Gula Gourmet <seu@gmail.com>"

SMTP_HOST=
SMTP_PORT=587
SMTP_USER=
SMTP_PASS=
SMTP_FROM="Doce Gula Gourmet <noreply@seudominio.com.br>"
'@

Write-Host ""
Write-Host "=== 4. Adicionar npm scripts ===" -ForegroundColor Cyan

$pkgPath = "package.json"
$pkg = Read-File $pkgPath
$changed = $false

if ($pkg -notmatch '"clean:all"') {
    $insert = [Environment]::NewLine + '    "clean:all": "node scripts/clean-all-test-data.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    $changed = $true
}
if ($pkg -notmatch '"predeploy"') {
    $insert = [Environment]::NewLine + '    "predeploy": "node scripts/pre-deploy-check.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    $changed = $true
}
if ($pkg -notmatch '"reset"') {
    $insert = [Environment]::NewLine + '    "reset": "node scripts/clean-all-test-data.js && node scripts/seed-cardapio-real.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    $changed = $true
}

if ($changed) {
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $pkgPath), $pkg, $utf8)
    Write-Host "  OK  package.json (clean:all, predeploy, reset)" -ForegroundColor Green
} else {
    Write-Host "  OK  scripts ja existiam" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "AGORA RODE ESTES 3 COMANDOS (em sequencia):" -ForegroundColor Yellow
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  1) npm run clean:all      (apaga TODOS os dados de teste)" -ForegroundColor Yellow
Write-Host "  2) npm run seed:cardapio  (recria o cardapio oficial)" -ForegroundColor Yellow
Write-Host "  3) npm run predeploy      (roda o checklist e mostra o status)" -ForegroundColor Yellow
Write-Host ""
Write-Host "Se quiser um atalho pros 2 primeiros:" -ForegroundColor DarkGray
Write-Host "  npm run reset" -ForegroundColor DarkGray
Write-Host ""

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "O QUE FOI CRIADO:" -ForegroundColor Green
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  scripts/clean-all-test-data.js  -> apaga pedidos, cupons," -ForegroundColor White
Write-Host "                                     bairros, produtos, categorias," -ForegroundColor White
Write-Host "                                     adicionais, usuarios @test.com" -ForegroundColor White
Write-Host "                                     (admin preservado)" -ForegroundColor White
Write-Host ""
Write-Host "  scripts/pre-deploy-check.js     -> valida JWT_SECRET, NODE_ENV," -ForegroundColor White
Write-Host "                                     APP_URL, SMTP, admin, produtos" -ForegroundColor White
Write-Host "                                     de teste restantes, etc" -ForegroundColor White
Write-Host ""
Write-Host "  .env.production.example         -> template com todas variaveis" -ForegroundColor White
Write-Host "                                     de producao (SMTP Resend/Gmail)" -ForegroundColor White
Write-Host ""
Write-Host "  npm scripts novos:" -ForegroundColor White
Write-Host "    clean:all  - limpa tudo" -ForegroundColor White
Write-Host "    predeploy  - checklist" -ForegroundColor White
Write-Host "    reset      - clean:all + seed:cardapio (atalho)" -ForegroundColor White