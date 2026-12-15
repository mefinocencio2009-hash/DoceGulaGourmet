import db from '../config/db.js';

function validar(body) {
  const erros = [];
  if (!body.rua?.trim()) erros.push('Rua obrigatoria');
  if (!body.numero?.trim()) erros.push('Numero obrigatorio');
  if (!body.bairro?.trim()) erros.push('Bairro obrigatorio');
  if (!body.cidade?.trim()) erros.push('Cidade obrigatoria');
  if (!body.cep?.trim()) erros.push('CEP obrigatorio');
  return erros;
}

export function listar(req, res) {
  const rows = db.prepare('SELECT * FROM addresses WHERE user_id = ? ORDER BY padrao DESC, id DESC').all(req.user.id);
  res.json({ enderecos: rows });
}

export function criar(req, res, next) {
  try {
    const erros = validar(req.body);
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });
    const { rua, numero, bairro, cidade, cep, complemento, padrao } = req.body;

    const tx = db.transaction(() => {
      const count = db.prepare('SELECT COUNT(*) as t FROM addresses WHERE user_id = ?').get(req.user.id).t;
      const marcarPadrao = padrao === true || count === 0 ? 1 : 0;
      if (marcarPadrao) db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
      const info = db.prepare('INSERT INTO addresses (user_id, rua, numero, bairro, cidade, cep, complemento, padrao) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(req.user.id, rua.trim(), numero.trim(), bairro.trim(), cidade.trim(), cep.trim(), complemento?.trim() || null, marcarPadrao);
      return db.prepare('SELECT * FROM addresses WHERE id = ?').get(info.lastInsertRowid);
    });
    res.status(201).json({ endereco: tx() });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM addresses WHERE id = ? AND user_id = ?').get(id, req.user.id);
    if (!atual) return res.status(404).json({ erro: 'Endereco nao encontrado' });

    const body = req.body;
    const erros = validar({ ...atual, ...body });
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });

    const rua = body.rua?.trim() ?? atual.rua;
    const numero = body.numero?.trim() ?? atual.numero;
    const bairro = body.bairro?.trim() ?? atual.bairro;
    const cidade = body.cidade?.trim() ?? atual.cidade;
    const cep = body.cep?.trim() ?? atual.cep;
    const complemento = body.complemento !== undefined ? (body.complemento?.trim() || null) : atual.complemento;

    const tx = db.transaction(() => {
      db.prepare('UPDATE addresses SET rua = ?, numero = ?, bairro = ?, cidade = ?, cep = ?, complemento = ? WHERE id = ?')
        .run(rua, numero, bairro, cidade, cep, complemento, id);
      if (body.padrao === true) {
        db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
        db.prepare('UPDATE addresses SET padrao = 1 WHERE id = ?').run(id);
      }
      return db.prepare('SELECT * FROM addresses WHERE id = ?').get(id);
    });
    res.json({ endereco: tx() });
  } catch (err) { next(err); }
}

export function deletar(req, res) {
  const { id } = req.params;
  const info = db.prepare('DELETE FROM addresses WHERE id = ? AND user_id = ?').run(id, req.user.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Endereco nao encontrado' });
  res.status(204).end();
}

export function definirPadrao(req, res) {
  const { id } = req.params;
  const atual = db.prepare('SELECT id FROM addresses WHERE id = ? AND user_id = ?').get(id, req.user.id);
  if (!atual) return res.status(404).json({ erro: 'Endereco nao encontrado' });
  const tx = db.transaction(() => {
    db.prepare('UPDATE addresses SET padrao = 0 WHERE user_id = ?').run(req.user.id);
    db.prepare('UPDATE addresses SET padrao = 1 WHERE id = ?').run(id);
  });
  tx();
  res.json({ ok: true });
}