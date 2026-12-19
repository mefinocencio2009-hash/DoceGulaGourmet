import db from '../config/db.js';

export function listarPublicos(req, res) {
  const { id } = req.params;
  const addons = db.prepare('SELECT id, nome, preco, ordem FROM product_addons WHERE product_id = ? AND ativo = 1 ORDER BY ordem, id').all(id);
  res.json({ addons });
}

export function listarAdmin(req, res) {
  const { id } = req.params;
  const addons = db.prepare('SELECT * FROM product_addons WHERE product_id = ? ORDER BY ordem, id').all(id);
  res.json({ addons });
}

export function criar(req, res, next) {
  try {
    const { id } = req.params;
    const { nome, preco, ordem } = req.body || {};
    if (!nome || !nome.trim()) return res.status(400).json({ erro: 'Nome obrigatorio' });
    if (preco === undefined || isNaN(Number(preco)) || Number(preco) < 0) {
      return res.status(400).json({ erro: 'Preco deve ser >= 0' });
    }
    const prod = db.prepare('SELECT id FROM products WHERE id = ?').get(id);
    if (!prod) return res.status(404).json({ erro: 'Produto nao encontrado' });

    const info = db.prepare(
      'INSERT INTO product_addons (product_id, nome, preco, ordem, ativo) VALUES (?, ?, ?, ?, 1)'
    ).run(id, nome.trim(), Number(preco), Number(ordem) || 0);
    const addon = db.prepare('SELECT * FROM product_addons WHERE id = ?').get(info.lastInsertRowid);
    res.status(201).json({ addon });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM product_addons WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Adicional nao encontrado' });
    const b = req.body || {};
    const nome = b.nome?.trim() || atual.nome;
    const preco = b.preco !== undefined ? Number(b.preco) : atual.preco;
    if (isNaN(preco) || preco < 0) return res.status(400).json({ erro: 'Preco invalido' });
    const ordem = b.ordem !== undefined ? Number(b.ordem) : atual.ordem;
    const ativo = b.ativo !== undefined ? Number(b.ativo) : atual.ativo;
    db.prepare('UPDATE product_addons SET nome = ?, preco = ?, ordem = ?, ativo = ? WHERE id = ?')
      .run(nome, preco, ordem, ativo, id);
    res.json({ addon: db.prepare('SELECT * FROM product_addons WHERE id = ?').get(id) });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const a = db.prepare('SELECT ativo FROM product_addons WHERE id = ?').get(id);
  if (!a) return res.status(404).json({ erro: 'Adicional nao encontrado' });
  const novo = a.ativo ? 0 : 1;
  db.prepare('UPDATE product_addons SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function deletar(req, res) {
  const info = db.prepare('DELETE FROM product_addons WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Adicional nao encontrado' });
  res.status(204).end();
}