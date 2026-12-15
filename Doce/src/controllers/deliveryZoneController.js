import db from '../config/db.js';

export function listarPublicas(req, res) {
  const rows = db.prepare('SELECT bairro, taxa, tempo_extra_min FROM delivery_zones WHERE ativo = 1 ORDER BY bairro').all();
  res.json({ bairros: rows });
}

export function listarTodas(req, res) {
  const rows = db.prepare('SELECT * FROM delivery_zones ORDER BY bairro').all();
  res.json({ bairros: rows });
}

export function criar(req, res, next) {
  try {
    const { bairro, taxa, tempo_extra_min } = req.body || {};
    if (!bairro || !bairro.trim()) return res.status(400).json({ erro: 'Bairro obrigatorio' });
    if (taxa === undefined || isNaN(Number(taxa)) || Number(taxa) < 0) return res.status(400).json({ erro: 'Taxa deve ser >= 0' });

    const bairroNorm = bairro.trim();
    if (db.prepare('SELECT id FROM delivery_zones WHERE bairro = ? COLLATE NOCASE').get(bairroNorm)) {
      return res.status(409).json({ erro: 'Ja existe uma zona para esse bairro' });
    }

    const info = db.prepare(
      'INSERT INTO delivery_zones (bairro, taxa, tempo_extra_min, ativo) VALUES (?, ?, ?, 1)'
    ).run(bairroNorm, Number(taxa), Number(tempo_extra_min) || 0);

    res.status(201).json({ bairro: db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(info.lastInsertRowid) });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Zona nao encontrada' });

    const body = req.body || {};
    const bairro = body.bairro?.trim() ?? atual.bairro;
    if (bairro !== atual.bairro) {
      if (db.prepare('SELECT id FROM delivery_zones WHERE bairro = ? COLLATE NOCASE AND id <> ?').get(bairro, id)) {
        return res.status(409).json({ erro: 'Ja existe uma zona para esse bairro' });
      }
    }
    const taxa = body.taxa !== undefined ? Number(body.taxa) : atual.taxa;
    const tempo_extra_min = body.tempo_extra_min !== undefined ? Number(body.tempo_extra_min) : atual.tempo_extra_min;

    db.prepare('UPDATE delivery_zones SET bairro = ?, taxa = ?, tempo_extra_min = ? WHERE id = ?')
      .run(bairro, taxa, tempo_extra_min, id);
    res.json({ bairro: db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(id) });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const z = db.prepare('SELECT ativo FROM delivery_zones WHERE id = ?').get(id);
  if (!z) return res.status(404).json({ erro: 'Zona nao encontrada' });
  const novo = z.ativo ? 0 : 1;
  db.prepare('UPDATE delivery_zones SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function deletar(req, res) {
  const info = db.prepare('DELETE FROM delivery_zones WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Zona nao encontrada' });
  res.status(204).end();
}