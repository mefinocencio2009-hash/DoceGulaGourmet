# fix-6b.ps1 - Corrige listar cupons + teste de duplicata
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

New-File "src/controllers/couponController.js" @'
import db from '../config/db.js';

export function validarCupomDb(codigo, subtotal) {
  if (!codigo) return { ok: false, erro: 'Cupom vazio' };
  const cupom = db.prepare('SELECT * FROM coupons WHERE codigo = ? AND ativo = 1').get(String(codigo).trim().toUpperCase());
  if (!cupom) return { ok: false, erro: 'Cupom invalido' };
  if (cupom.validade && new Date(cupom.validade) < new Date()) return { ok: false, erro: 'Cupom expirado' };
  if (cupom.usos_maximos !== null && cupom.usos_atuais >= cupom.usos_maximos) return { ok: false, erro: 'Cupom esgotado' };
  if (subtotal < cupom.minimo_compra) return { ok: false, erro: 'Minimo de R$ ' + cupom.minimo_compra.toFixed(2) + ' para este cupom' };
  let desconto = cupom.tipo === 'percentual' ? (subtotal * cupom.valor / 100) : cupom.valor;
  desconto = Math.min(desconto, subtotal);
  return { ok: true, cupom, desconto };
}

export function validar(req, res) {
  const { codigo, subtotal } = req.body || {};
  if (!codigo || subtotal === undefined) return res.status(400).json({ erro: 'codigo e subtotal obrigatorios' });
  const r = validarCupomDb(codigo, Number(subtotal));
  if (!r.ok) return res.status(400).json({ erro: r.erro });
  res.json({ cupom: { id: r.cupom.id, codigo: r.cupom.codigo, tipo: r.cupom.tipo, valor: r.cupom.valor }, desconto: r.desconto });
}

// FIX: tabela coupons nao tem criado_em -> usa id DESC
export function listar(req, res) {
  const rows = db.prepare('SELECT * FROM coupons ORDER BY id DESC').all();
  res.json({ cupons: rows });
}

export function criar(req, res, next) {
  try {
    const { codigo, tipo, valor, minimo_compra, validade, usos_maximos, ativo } = req.body || {};
    if (!codigo || !codigo.trim()) return res.status(400).json({ erro: 'Codigo obrigatorio' });
    if (!['percentual', 'fixo'].includes(tipo)) return res.status(400).json({ erro: 'Tipo invalido' });
    if (!valor || Number(valor) <= 0) return res.status(400).json({ erro: 'Valor deve ser > 0' });

    const codigoNorm = codigo.trim().toUpperCase();
    if (db.prepare('SELECT id FROM coupons WHERE codigo = ?').get(codigoNorm)) {
      return res.status(409).json({ erro: 'Ja existe um cupom com este codigo' });
    }
    const info = db.prepare('INSERT INTO coupons (codigo, tipo, valor, minimo_compra, validade, usos_maximos, ativo) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(codigoNorm, tipo, Number(valor), Number(minimo_compra) || 0, validade || null, usos_maximos ? Number(usos_maximos) : null, ativo !== undefined ? Number(ativo) : 1);
    const cupom = db.prepare('SELECT * FROM coupons WHERE id = ?').get(info.lastInsertRowid);
    res.status(201).json({ cupom });
  } catch (err) {
    // Se UNIQUE constraint escapar, retorna 409 em vez de 500
    if (err && err.code === 'SQLITE_CONSTRAINT_UNIQUE') {
      return res.status(409).json({ erro: 'Ja existe um cupom com este codigo' });
    }
    next(err);
  }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM coupons WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Cupom nao encontrado' });
    const b = req.body || {};
    const codigo = b.codigo?.trim().toUpperCase() ?? atual.codigo;
    if (codigo !== atual.codigo) {
      if (db.prepare('SELECT id FROM coupons WHERE codigo = ? AND id <> ?').get(codigo, id)) {
        return res.status(409).json({ erro: 'Ja existe um cupom com este codigo' });
      }
    }
    const tipo = b.tipo ?? atual.tipo;
    const valor = b.valor !== undefined ? Number(b.valor) : atual.valor;
    const minimo = b.minimo_compra !== undefined ? Number(b.minimo_compra) : atual.minimo_compra;
    const validade = b.validade !== undefined ? (b.validade || null) : atual.validade;
    const max = b.usos_maximos !== undefined ? (b.usos_maximos ? Number(b.usos_maximos) : null) : atual.usos_maximos;
    const ativo = b.ativo !== undefined ? Number(b.ativo) : atual.ativo;

    db.prepare('UPDATE coupons SET codigo = ?, tipo = ?, valor = ?, minimo_compra = ?, validade = ?, usos_maximos = ?, ativo = ? WHERE id = ?')
      .run(codigo, tipo, valor, minimo, validade, max, ativo, id);
    res.json({ cupom: db.prepare('SELECT * FROM coupons WHERE id = ?').get(id) });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const c = db.prepare('SELECT ativo FROM coupons WHERE id = ?').get(id);
  if (!c) return res.status(404).json({ erro: 'Cupom nao encontrado' });
  const novo = c.ativo ? 0 : 1;
  db.prepare('UPDATE coupons SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function deletar(req, res) {
  const info = db.prepare('DELETE FROM coupons WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Cupom nao encontrado' });
  res.status(204).end();
}
'@

# Atualiza so o teste 12 (duplicado) para ser auto-contido
$testPath = Join-Path (Get-Location) "tests\api-6b.spec.js"
$testContent = Get-Content $testPath -Raw
$oldTest = @'
  test('cupom duplicado retorna 409', async ({ request }) => {
    const r = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo, tipo: 'percentual', valor: 5 }
    });
    expect(r.status()).toBe(409);
  });
'@
$newTest = @'
  test('cupom duplicado retorna 409', async ({ request }) => {
    const codigoDup = 'DUP' + Date.now() + Math.floor(Math.random() * 1000);
    // Cria a primeira vez
    const r1 = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo: codigoDup, tipo: 'percentual', valor: 5 }
    });
    expect(r1.ok()).toBeTruthy();
    // Tenta criar de novo com o mesmo codigo
    const r2 = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo: codigoDup, tipo: 'percentual', valor: 5 }
    });
    expect(r2.status()).toBe(409);
  });
'@
$testContent = $testContent.Replace($oldTest, $newTest)
[System.IO.File]::WriteAllText($testPath, $testContent, $utf8)
Write-Host "OK  tests/api-6b.spec.js (teste duplicado isolado)" -ForegroundColor Green

Write-Host ""
Write-Host "Fix aplicado. Agora reinicie o servidor e rode npm test" -ForegroundColor Cyan