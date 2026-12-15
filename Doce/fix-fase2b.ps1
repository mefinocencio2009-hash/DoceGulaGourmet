# fix-fase2b.ps1 - Forca atualizacao de PUBLICAS + insere defaults no DB
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

Write-Host ""
Write-Host "=== 1. Forcando PUBLICAS em settingsController.js ===" -ForegroundColor Cyan

$scPath = "src\controllers\settingsController.js"
$sc = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $scPath), [System.Text.Encoding]::UTF8)
$novoPublicas = "const PUBLICAS = ['tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'whatsapp_loja', 'nome_loja', 'endereco_loja', 'promo_ativo', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_ativo', 'sobre_titulo', 'sobre_texto'];"

# Regex que pega qualquer variacao de espacos/quebras
$sc = $sc -replace "const PUBLICAS = \[[^\]]*\];", $novoPublicas
[System.IO.File]::WriteAllText((Join-Path (Get-Location) $scPath), $sc, $utf8)
Write-Host "  OK  settingsController.js atualizado" -ForegroundColor Green

Write-Host ""
Write-Host "=== 2. Criando script de seed de settings ===" -ForegroundColor Cyan

$jsContent = @'
import 'dotenv/config';
import db from '../src/config/db.js';

const defaults = {
  promo_ativo: '0',
  promo_titulo: 'Promocao do dia',
  promo_subtitulo: 'Confira a oferta especial de hoje!',
  promo_cor: 'primaria',
  sobre_ativo: '0',
  sobre_titulo: 'Sobre a Doce Gula',
  sobre_texto: 'Lanches e doces artesanais feitos com carinho. Ingredientes frescos, receitas de familia.'
};

let inserted = 0;
for (const [k, v] of Object.entries(defaults)) {
  const r = db.prepare('INSERT OR IGNORE INTO settings (key, value) VALUES (?, ?)').run(k, v);
  if (r.changes > 0) inserted++;
}
console.log('Settings defaults: ' + inserted + ' inseridos (de ' + Object.keys(defaults).length + ' totais)');
'@

$fixPath = "scripts\_fix-settings.js"
[System.IO.File]::WriteAllText((Join-Path (Get-Location) $fixPath), $jsContent, $utf8)
Write-Host "  OK  scripts\_fix-settings.js criado" -ForegroundColor Green

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) node scripts\_fix-settings.js   (insere defaults no DB)" -ForegroundColor Yellow
Write-Host "  2) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  3) npm test   (esperado: 78 passed)" -ForegroundColor Yellow
Write-Host ""