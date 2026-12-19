import db from '../config/db.js';
import { unlink } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
const UPLOAD_DIR = join(__dirname, '..', '..', 'public', 'img', 'uploads');

function validarProduto(body) {
  const erros = [];
  if (!body.nome || !String(body.nome).trim()) erros.push('Nome e obrigatorio');
  if (body.preco === undefined || isNaN(Number(body.preco)) || Number(body.preco) < 0) {
    erros.push('Preco deve ser um numero >= 0');
  }
  if (body.estoque !== undefined && (!Number.isInteger(Number(body.estoque)) || Number(body.estoque) < 0)) {
    erros.push('Estoque deve ser um inteiro >= 0');
  }
  return erros;
}

export function listarAtivos(req, res) {
  const { categoria_id, busca } = req.query;
  let sql = `
    SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, p.categoria_id, c.nome AS categoria_nome, p.criado_em
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    WHERE p.ativo = 1
  `;
  const params = [];
  if (categoria_id) { sql += ' AND p.categoria_id = ?'; params.push(categoria_id); }
  if (busca) { sql += ' AND (p.nome LIKE ? OR p.descricao LIKE ?)'; const termo = '%' + busca + '%'; params.push(termo, termo); }
  sql += ' ORDER BY p.nome';
  const produtos = db.prepare(sql).all(...params);

  // Badges: top 3 mais vendidos + novos (se <= 5 novos)
  const topIds = db.prepare(
    "SELECT oi.produto_id FROM order_items oi INNER JOIN orders o ON o.id = oi.pedido_id " +
    "WHERE o.status <> 'CANCELADO' AND oi.produto_id IS NOT NULL " +
    "GROUP BY oi.produto_id ORDER BY SUM(oi.quantidade) DESC LIMIT 3"
  ).all().map(r => r.produto_id);
  const now = Date.now();
  const SETE_DIAS = 7 * 24 * 3600 * 1000;
  const novos = produtos.filter(p => p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS);
  const mostrarNovo = novos.length <= 5;

  const addonsCounts = {};
  db.prepare('SELECT product_id, COUNT(*) as c FROM product_addons WHERE ativo = 1 GROUP BY product_id').all().forEach(r => {
    addonsCounts[r.product_id] = r.c;
  });
  for (const p of produtos) {
    p.badge_top = topIds.includes(p.id);
    p.badge_novo = mostrarNovo && p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS;
    p.addons_count = addonsCounts[p.id] || 0;
    delete p.criado_em;
  }
  res.json({ produtos });
}

export function listarTodos(req, res) {
  const pagina = Math.max(1, Number(req.query.pagina) || 1);
  const porPagina = Math.min(100, Math.max(1, Number(req.query.por_pagina) || 20));
  const offset = (pagina - 1) * porPagina;
  const total = db.prepare('SELECT COUNT(*) as t FROM products').get().t;
  const produtos = db.prepare(`
    SELECT p.*, c.nome AS categoria_nome
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    ORDER BY p.criado_em DESC
    LIMIT ? OFFSET ?
  `).all(porPagina, offset);
  res.json({
    produtos,
    total,
    pagina,
    por_pagina: porPagina,
    total_paginas: Math.max(1, Math.ceil(total / porPagina))
  });
}

export function buscarPorId(req, res) {
  const { id } = req.params;
  const produto = db.prepare(`
    SELECT p.*, c.nome AS categoria_nome
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    WHERE p.id = ?
  `).get(id);
  if (!produto || !produto.ativo) return res.status(404).json({ erro: 'Produto nao encontrado' });
  const addons = db.prepare('SELECT id, nome, preco, ordem FROM product_addons WHERE product_id = ? AND ativo = 1 ORDER BY ordem, id').all(id);
  res.json({ produto: Object.assign({}, produto, { addons }) });
}

export function criar(req, res, next) {
  try {
    const erros = validarProduto(req.body);
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });

    const { nome, descricao, preco, categoria_id, estoque } = req.body;
    if (categoria_id) {
      const cat = db.prepare('SELECT id FROM categories WHERE id = ?').get(categoria_id);
      if (!cat) return res.status(400).json({ erro: 'Categoria invalida' });
    }
    const imagem_url = req.file ? '/img/uploads/' + req.file.filename : null;

    const info = db.prepare(`
      INSERT INTO products (nome, descricao, preco, categoria_id, imagem_url, estoque, ativo)
      VALUES (?, ?, ?, ?, ?, ?, 1)
    `).run(nome.trim(), descricao?.trim() || null, Number(preco), categoria_id || null, imagem_url, Number(estoque) || 0);

    const produto = db.prepare('SELECT * FROM products WHERE id = ?').get(info.lastInsertRowid);
    res.status(201).json({ produto });
  } catch (err) { next(err); }
}

export async function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM products WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Produto nao encontrado' });

    const erros = validarProduto({ ...atual, ...req.body });
    if (erros.length) return res.status(400).json({ erro: erros.join('; ') });

    const nome = req.body.nome?.trim() ?? atual.nome;
    const descricao = req.body.descricao !== undefined ? (req.body.descricao?.trim() || null) : atual.descricao;
    const preco = req.body.preco !== undefined ? Number(req.body.preco) : atual.preco;
    const categoria_id = req.body.categoria_id !== undefined ? (req.body.categoria_id || null) : atual.categoria_id;
    const estoque = req.body.estoque !== undefined ? Number(req.body.estoque) : atual.estoque;
    const ativo = req.body.ativo !== undefined ? Number(req.body.ativo) : atual.ativo;

    if (categoria_id) {
      const cat = db.prepare('SELECT id FROM categories WHERE id = ?').get(categoria_id);
      if (!cat) return res.status(400).json({ erro: 'Categoria invalida' });
    }

    let imagem_url = atual.imagem_url;
    if (req.file) {
      imagem_url = '/img/uploads/' + req.file.filename;
      if (atual.imagem_url && atual.imagem_url.startsWith('/img/uploads/')) {
        const antiga = join(UPLOAD_DIR, atual.imagem_url.replace('/img/uploads/', ''));
        await unlink(antiga).catch(() => {});
      }
    }

    db.prepare(`
      UPDATE products SET nome = ?, descricao = ?, preco = ?, categoria_id = ?, imagem_url = ?, estoque = ?, ativo = ? WHERE id = ?
    `).run(nome, descricao, preco, categoria_id, imagem_url, estoque, ativo, id);

    const produto = db.prepare('SELECT * FROM products WHERE id = ?').get(id);
    res.json({ produto });
  } catch (err) { next(err); }
}

export async function deletar(req, res, next) {
  try {
    const { id } = req.params;
    const produto = db.prepare('SELECT * FROM products WHERE id = ?').get(id);
    if (!produto) return res.status(404).json({ erro: 'Produto nao encontrado' });
    const usado = db.prepare('SELECT COUNT(*) as total FROM order_items WHERE produto_id = ?').get(id);
    if (usado.total > 0) return res.status(409).json({ erro: 'Produto tem pedidos no historico. Desative em vez de excluir.' });
    if (produto.imagem_url && produto.imagem_url.startsWith('/img/uploads/')) {
      const caminho = join(UPLOAD_DIR, produto.imagem_url.replace('/img/uploads/', ''));
      await unlink(caminho).catch(() => {});
    }
    db.prepare('DELETE FROM products WHERE id = ?').run(id);
    res.status(204).end();
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const p = db.prepare('SELECT ativo FROM products WHERE id = ?').get(id);
  if (!p) return res.status(404).json({ erro: 'Produto nao encontrado' });
  const novo = p.ativo ? 0 : 1;
  db.prepare('UPDATE products SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function ajustarEstoque(req, res) {
  const { id } = req.params;
  const { estoque } = req.body || {};
  if (!Number.isInteger(Number(estoque)) || Number(estoque) < 0) {
    return res.status(400).json({ erro: 'Estoque deve ser um inteiro >= 0' });
  }
  const p = db.prepare('SELECT id FROM products WHERE id = ?').get(id);
  if (!p) return res.status(404).json({ erro: 'Produto nao encontrado' });
  db.prepare('UPDATE products SET estoque = ? WHERE id = ?').run(Number(estoque), id);
  res.json({ id: Number(id), estoque: Number(estoque) });
}
export function maisPedidos(req, res) {
  const limit = Math.min(Number(req.query.limit) || 6, 20);
  const rows = db.prepare(
    "SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, " +
    "p.categoria_id, c.nome AS categoria_nome, SUM(oi.quantidade) as total_vendido " +
    "FROM products p " +
    "INNER JOIN order_items oi ON oi.produto_id = p.id " +
    "INNER JOIN orders o ON o.id = oi.pedido_id AND o.status <> 'CANCELADO' " +
    "LEFT JOIN categories c ON c.id = p.categoria_id " +
    "WHERE p.ativo = 1 " +
    "GROUP BY p.id " +
    "ORDER BY total_vendido DESC " +
    "LIMIT ?"
  ).all(limit);
  res.json({ produtos: rows });
}