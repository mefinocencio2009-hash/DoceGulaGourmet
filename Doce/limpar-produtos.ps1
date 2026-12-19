# limpar-produtos.ps1 - Deleta todos os produtos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$js = @'
import 'dotenv/config';
import db from '../src/config/db.js';

const total = db.prepare('SELECT COUNT(*) as t FROM products').get().t;
console.log('');
console.log('Total de produtos atuais: ' + total);

if (total === 0) {
  console.log('Nada para deletar.');
  process.exit(0);
}

const tx = db.transaction(() => {
  db.prepare('DELETE FROM products').run();
});
tx();

console.log('OK  ' + total + ' produtos deletados');
console.log('');
console.log('Categorias mantidas:');
const cats = db.prepare('SELECT id, nome FROM categories ORDER BY ordem').all();
for (const c of cats) console.log('  #' + c.id + ' ' + c.nome);
console.log('');
console.log('Pedidos antigos preservados (snapshot).');
console.log('Pronto! Agora cadastre os produtos reais em /admin/produtos.html');
'@

$scriptsDir = Join-Path (Get-Location) "scripts"
if (-not (Test-Path $scriptsDir)) { New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null }
$path = Join-Path (Get-Location) "scripts\limpar-produtos.js"
[System.IO.File]::WriteAllText($path, $js, $utf8)
Write-Host "OK  scripts/limpar-produtos.js" -ForegroundColor Green

$pkgPath = Join-Path (Get-Location) "package.json"
$pkg = [System.IO.File]::ReadAllText($pkgPath, [System.Text.Encoding]::UTF8)
if ($pkg -notmatch '"clean:produtos"') {
    $insert = [Environment]::NewLine + '    "clean:produtos": "node scripts/limpar-produtos.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    [System.IO.File]::WriteAllText($pkgPath, $pkg, $utf8)
    Write-Host "OK  package.json (clean:produtos)" -ForegroundColor Green
}

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "Agora rode:" -ForegroundColor Yellow
Write-Host "  npm run clean:produtos" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Cyan