import db from '../config/db.js';

export function listarAtivas(req, res) {
  const cats = db.prepare(
    'SELECT id, nome, ordem, ativo FROM categories WHERE ativo = 1 ORDER BY ordem, nome'
  ).all();
  res.json({ categorias: cats });
}

export function listarTodas(req, res) {
  const cats = db.prepare(
    'SELECT id, nome, ordem, ativo FROM categories ORDER BY ordem, nome'
  ).all();
  res.json({ categorias: cats });
}

export function criar(req, res, next) {
  try {
    const { nome, ordem } = req.body || {};
    if (!nome || !nome.trim()) {
      return res.status(400).json({ erro: 'Nome e obrigatorio' });
    }
    const existe = db.prepare('SELECT id FROM categories WHERE nome = ?').get(nome.trim());
    if (existe) return res.status(409).json({ erro: 'Categoria ja existe' });

    const info = db.prepare(
      'INSERT INTO categories (nome, ordem) VALUES (?, ?)'
    ).run(nome.trim(), Number(ordem) || 0);

    const cat = db.prepare('SELECT * FROM categories WHERE id = ?').get(info.lastInsertRowid);
    res.status(201).json({ categoria: cat });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const { nome, ordem, ativo } = req.body || {};
    const cat = db.prepare('SELECT * FROM categories WHERE id = ?').get(id);
    if (!cat) return res.status(404).json({ erro: 'Categoria nao encontrada' });

    const novoNome = nome?.trim() || cat.nome;
    if (novoNome !== cat.nome) {
      const existe = db.prepare('SELECT id FROM categories WHERE nome = ? AND id <> ?').get(novoNome, id);
      if (existe) return res.status(409).json({ erro: 'Ja existe uma categoria com esse nome' });
    }

    db.prepare('UPDATE categories SET nome = ?, ordem = ?, ativo = ? WHERE id = ?')
      .run(novoNome, ordem ?? cat.ordem, ativo ?? cat.ativo, id);

    const atualizada = db.prepare('SELECT * FROM categories WHERE id = ?').get(id);
    res.json({ categoria: atualizada });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res, next) {
  try {
    const { id } = req.params;
    const cat = db.prepare('SELECT ativo FROM categories WHERE id = ?').get(id);
    if (!cat) return res.status(404).json({ erro: 'Categoria nao encontrada' });
    const novo = cat.ativo ? 0 : 1;
    db.prepare('UPDATE categories SET ativo = ? WHERE id = ?').run(novo, id);
    res.json({ id: Number(id), ativo: novo });
  } catch (err) { next(err); }
}

export function deletar(req, res, next) {
  try {
    const { id } = req.params;
    const produtos = db.prepare('SELECT COUNT(*) as total FROM products WHERE categoria_id = ?').get(id);
    if (produtos.total > 0) {
      return res.status(409).json({ erro: 'Existem produtos usando essa categoria. Desative-a em vez de excluir.' });
    }
    const info = db.prepare('DELETE FROM categories WHERE id = ?').run(id);
    if (info.changes === 0) return res.status(404).json({ erro: 'Categoria nao encontrada' });
    res.status(204).end();
  } catch (err) { next(err); }
}