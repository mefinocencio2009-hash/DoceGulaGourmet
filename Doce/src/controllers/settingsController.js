import db from '../config/db.js';

const PUBLICAS = ['tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'whatsapp_loja', 'nome_loja', 'endereco_loja', 'promo_ativo', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_ativo', 'sobre_titulo', 'sobre_texto'];

export function publicas(req, res) {
  const placeholders = PUBLICAS.map(() => '?').join(',');
  const rows = db.prepare('SELECT key, value FROM settings WHERE key IN (' + placeholders + ')').all(...PUBLICAS);
  const out = {};
  for (const r of rows) out[r.key] = r.value;
  res.json(out);
}

export function todas(req, res) {
  const rows = db.prepare('SELECT key, value FROM settings').all();
  const out = {};
  for (const r of rows) out[r.key] = r.value;
  res.json(out);
}

export function atualizar(req, res, next) {
  try {
    const body = req.body || {};
    const stmt = db.prepare('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)');
    const tx = db.transaction(() => {
      for (const [k, v] of Object.entries(body)) {
        if (PUBLICAS.includes(k)) stmt.run(k, String(v));
      }
    });
    tx();
    res.json({ ok: true });
  } catch (err) { next(err); }
}