# setup-etapa3.ps1 - Etapa 3: CRUD de Categorias e Produtos + Upload de imagem
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# Pasta de uploads + .gitkeep
$uploadsDir = Join-Path (Get-Location) "public\img\uploads"
if (-not (Test-Path $uploadsDir)) { New-Item -ItemType Directory -Force -Path $uploadsDir | Out-Null }
$gitkeep = Join-Path $uploadsDir ".gitkeep"
if (-not (Test-Path $gitkeep)) { [System.IO.File]::WriteAllText($gitkeep, "", $utf8) }
Write-Host "OK  public/img/uploads/ (com .gitkeep)" -ForegroundColor Green

New-File "package.json" @'
{
  "name": "doce-gula",
  "version": "1.0.0",
  "description": "Loja de lanches e doces - Doce Gula",
  "type": "module",
  "main": "src/server.js",
  "scripts": {
    "dev": "nodemon src/server.js",
    "start": "node src/server.js",
    "db:reset": "node -e \"const fs=require('fs');const p='database/docegula.db';if(fs.existsSync(p))fs.unlinkSync(p);console.log('Banco apagado. Ele sera recriado ao subir o servidor.');\"",
    "seed:admin": "node scripts/seed-admin.js"
  },
  "keywords": ["lanches", "doces", "delivery"],
  "author": "Doce Gula",
  "license": "ISC",
  "dependencies": {
    "better-sqlite3": "^13.0.3",
    "cors": "^2.8.5",
    "dotenv": "^16.4.7",
    "express": "^4.21.2",
    "express-rate-limit": "^7.5.0",
    "helmet": "^8.0.0",
    "jsonwebtoken": "^9.0.2",
    "multer": "^2.0.1"
  },
  "devDependencies": {
    "nodemon": "^3.1.9"
  }
}
'@

New-File "src/middleware/upload.js" @'
import multer from 'multer';
import { randomBytes } from 'node:crypto';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
const UPLOAD_DIR = join(__dirname, '..', '..', 'public', 'img', 'uploads');

const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, UPLOAD_DIR),
  filename: (req, file, cb) => {
    const ext = extname(file.originalname).toLowerCase();
    const nome = randomBytes(16).toString('hex') + ext;
    cb(null, nome);
  }
});

const fileFilter = (req, file, cb) => {
  const permitidos = ['image/jpeg', 'image/png', 'image/webp'];
  if (!permitidos.includes(file.mimetype)) {
    return cb(new Error('Formato de imagem nao suportado. Use JPG, PNG ou WEBP.'));
  }
  cb(null, true);
};

export const uploadImagem = multer({
  storage,
  fileFilter,
  limits: { fileSize: 5 * 1024 * 1024 }
}).single('imagem');
'@

New-File "src/controllers/categoryController.js" @'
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
'@

New-File "src/controllers/productController.js" @'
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
    SELECT p.id, p.nome, p.descricao, p.preco, p.imagem_url, p.estoque, p.categoria_id, c.nome AS categoria_nome
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    WHERE p.ativo = 1
  `;
  const params = [];
  if (categoria_id) { sql += ' AND p.categoria_id = ?'; params.push(categoria_id); }
  if (busca) { sql += ' AND (p.nome LIKE ? OR p.descricao LIKE ?)'; const termo = '%' + busca + '%'; params.push(termo, termo); }
  sql += ' ORDER BY p.nome';
  const produtos = db.prepare(sql).all(...params);
  res.json({ produtos });
}

export function listarTodos(req, res) {
  const produtos = db.prepare(`
    SELECT p.*, c.nome AS categoria_nome
    FROM products p
    LEFT JOIN categories c ON c.id = p.categoria_id
    ORDER BY p.criado_em DESC
  `).all();
  res.json({ produtos });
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
  res.json({ produto });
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
    `).run(
      nome.trim(),
      descricao?.trim() || null,
      Number(preco),
      categoria_id || null,
      imagem_url,
      Number(estoque) || 0
    );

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
      UPDATE products
      SET nome = ?, descricao = ?, preco = ?, categoria_id = ?, imagem_url = ?, estoque = ?, ativo = ?
      WHERE id = ?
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
    if (usado.total > 0) {
      return res.status(409).json({ erro: 'Produto tem pedidos no historico. Desative em vez de excluir.' });
    }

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
'@

New-File "src/routes/categories.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import {
  listarAtivas, listarTodas, criar, atualizar, toggleAtivo, deletar
} from '../controllers/categoryController.js';

const router = Router();

router.get('/', listarAtivas);

router.get('/todas', autenticar, autorizarAdmin, listarTodas);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

New-File "src/routes/products.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { uploadImagem } from '../middleware/upload.js';
import {
  listarAtivos, listarTodos, buscarPorId, criar, atualizar, deletar, toggleAtivo, ajustarEstoque
} from '../controllers/productController.js';

const router = Router();

router.get('/', listarAtivos);
router.get('/admin/todos', autenticar, autorizarAdmin, listarTodos);
router.get('/:id', buscarPorId);

router.post('/', autenticar, autorizarAdmin, uploadImagem, criar);
router.put('/:id', autenticar, autorizarAdmin, uploadImagem, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.patch('/:id/estoque', autenticar, autorizarAdmin, ajustarEstoque);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

New-File "src/server.js" @'
import 'dotenv/config';
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import './config/db.js';
import { globalLimiter } from './middleware/rateLimit.js';
import { notFound, errorHandler } from './middleware/errorHandler.js';
import authRoutes from './routes/auth.js';
import categoryRoutes from './routes/categories.js';
import productRoutes from './routes/products.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;

app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  }
}));

app.use(cors({
  origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true,
  credentials: true
}));

app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);
app.use('/api/categorias', categoryRoutes);
app.use('/api/produtos', productRoutes);

app.use(express.static(join(__dirname, '..', 'public')));

app.get('/api/health', (req, res) => {
  res.json({
    status: 'ok',
    servico: 'Doce Gula API',
    versao: '1.0.0',
    ambiente: process.env.NODE_ENV || 'development',
    timestamp: new Date().toISOString()
  });
});

app.get('/', (req, res) => {
  res.sendFile(join(__dirname, '..', 'public', 'index.html'));
});

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/api/health`);
});
'@

Write-Host ""
Write-Host "Etapa 3 concluida: 8 arquivos + pasta de uploads." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora rode:" -ForegroundColor Yellow
Write-Host "  1) npm install   (instala o multer)" -ForegroundColor Yellow
Write-Host "  2) npm run dev" -ForegroundColor Yellow