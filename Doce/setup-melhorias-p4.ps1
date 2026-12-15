# setup-melhorias-p4.ps1 - Etapa 4 final: imagem + paginacao + filtro
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# 1. Utils: comprimir imagem
New-File "src/utils/imagem.js" @'
import sharp from 'sharp';
import { readFile, writeFile } from 'node:fs/promises';

export async function comprimirImagem(caminho) {
  const buffer = await readFile(caminho);
  const metadata = await sharp(buffer).metadata();
  const pipeline = sharp(buffer).resize({ width: 800, withoutEnlargement: true });

  if (metadata.format === 'jpeg' || metadata.format === 'jpg') {
    pipeline.jpeg({ quality: 82, mozjpeg: true });
  } else if (metadata.format === 'webp') {
    pipeline.webp({ quality: 82 });
  }
  // PNG: mantem lossless (so resize)

  const output = await pipeline.toBuffer();
  await writeFile(caminho, output);

  return {
    original: buffer.length,
    comprimido: output.length,
    formato: metadata.format,
    reducao_pct: buffer.length > 0 ? Math.round((1 - output.length / buffer.length) * 100) : 0
  };
}
'@

# 2. upload.js com processarImagem
New-File "src/middleware/upload.js" @'
import multer from 'multer';
import { randomBytes } from 'node:crypto';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { comprimirImagem } from '../utils/imagem.js';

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

// Middleware que comprime a imagem apos o multer salvar
export async function processarImagem(req, res, next) {
  if (!req.file) return next();
  try {
    const r = await comprimirImagem(req.file.path);
    console.log('Imagem comprimida: ' + r.original + ' -> ' + r.comprimido + ' bytes (' + r.reducao_pct + '% reducao)');
    next();
  } catch (err) {
    console.error('Erro ao comprimir imagem:', err.message);
    next(); // segue mesmo se falhar
  }
}
'@

# 3. routes/products.js com processarImagem
New-File "src/routes/products.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { uploadImagem, processarImagem } from '../middleware/upload.js';
import {
  listarAtivos, listarTodos, buscarPorId, criar, atualizar, deletar, toggleAtivo, ajustarEstoque
} from '../controllers/productController.js';

const router = Router();

router.get('/', listarAtivos);
router.get('/admin/todos', autenticar, autorizarAdmin, listarTodos);
router.get('/:id', buscarPorId);

router.post('/', autenticar, autorizarAdmin, uploadImagem, processarImagem, criar);
router.put('/:id', autenticar, autorizarAdmin, uploadImagem, processarImagem, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.patch('/:id/estoque', autenticar, autorizarAdmin, ajustarEstoque);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

# 4. productController.js com paginacao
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
'@

# 5. orderController: paginacao no listarTodos
$orderCtrlPath = Join-Path (Get-Location) "src\controllers\orderController.js"
$orderCtrl = Get-Content $orderCtrlPath -Raw
$oldListar = @'
export function listarTodos(req, res) {
  const { status } = req.query;
  let sql = 'SELECT o.*, u.nome AS cliente_nome FROM orders o LEFT JOIN users u ON u.id = o.cliente_id';
  const params = [];
  if (status) { sql += ' WHERE o.status = ?'; params.push(status); }
  sql += ' ORDER BY o.criado_em DESC LIMIT 200';
  res.json({ pedidos: db.prepare(sql).all(...params) });
}
'@
$newListar = @'
export function listarTodos(req, res) {
  const pagina = Math.max(1, Number(req.query.pagina) || 1);
  const porPagina = Math.min(500, Math.max(1, Number(req.query.por_pagina) || 20));
  const offset = (pagina - 1) * porPagina;
  const { status } = req.query;

  let whereSql = '';
  const params = [];
  if (status) { whereSql = ' WHERE o.status = ?'; params.push(status); }

  const total = db.prepare('SELECT COUNT(*) as t FROM orders o' + whereSql).get(...params).t;
  const pedidos = db.prepare(
    'SELECT o.*, u.nome AS cliente_nome FROM orders o LEFT JOIN users u ON u.id = o.cliente_id' +
    whereSql + ' ORDER BY o.criado_em DESC LIMIT ? OFFSET ?'
  ).all(...params, porPagina, offset);

  res.json({
    pedidos,
    total,
    pagina,
    por_pagina: porPagina,
    total_paginas: Math.max(1, Math.ceil(total / porPagina))
  });
}
'@
if ($orderCtrl.Contains($oldListar)) {
    $orderCtrl = $orderCtrl.Replace($oldListar, $newListar)
    [System.IO.File]::WriteAllText($orderCtrlPath, $orderCtrl, $utf8)
    Write-Host "OK  src/controllers/orderController.js (paginacao)" -ForegroundColor Green
} else {
    Write-Host "SKIP orderController (padrao nao encontrado)" -ForegroundColor Yellow
}

# 6. statsController com periodo
New-File "src/controllers/statsController.js" @'
import db from '../config/db.js';

export function kpis(req, res) {
  const periodo = req.query.periodo || 'hoje';
  let whereDate;
  if (periodo === 'hoje') whereDate = "date(criado_em) = date('now','localtime')";
  else if (periodo === '7d') whereDate = "criado_em >= date('now','localtime','-7 days')";
  else if (periodo === '30d') whereDate = "criado_em >= date('now','localtime','-30 days')";
  else whereDate = "date(criado_em) = date('now','localtime')";

  const total = db.prepare(
    "SELECT COUNT(*) as total, COALESCE(SUM(total), 0) as faturamento FROM orders WHERE " + whereDate + " AND status <> 'CANCELADO'"
  ).get();
  const andamento = db.prepare(
    "SELECT COUNT(*) as total FROM orders WHERE status IN ('PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA')"
  ).get();
  res.json({
    pedidos_hoje: total.total,
    faturamento_hoje: total.faturamento,
    ticket_medio: total.total > 0 ? total.faturamento / total.total : 0,
    em_andamento: andamento.total,
    periodo
  });
}

export function vendasPorDia(req, res) {
  const dias = Math.min(Number(req.query.dias) || 7, 90);
  const rows = db.prepare(
    "SELECT date(criado_em) as dia, COUNT(*) as pedidos, COALESCE(SUM(total),0) as faturamento " +
    "FROM orders WHERE status <> 'CANCELADO' AND criado_em >= date('now','localtime','-' || ? || ' days') " +
    "GROUP BY date(criado_em) ORDER BY dia"
  ).all(dias);
  res.json({ dias: rows });
}

export function topProdutos(req, res) {
  const limit = Math.min(Number(req.query.limit) || 5, 20);
  const rows = db.prepare(
    "SELECT oi.produto_nome as nome, SUM(oi.quantidade) as quantidade, SUM(oi.subtotal) as total " +
    "FROM order_items oi JOIN orders o ON o.id = oi.pedido_id " +
    "WHERE o.status <> 'CANCELADO' GROUP BY oi.produto_nome ORDER BY quantidade DESC LIMIT ?"
  ).all(limit);
  res.json({ produtos: rows });
}

export function vendasPorCategoria(req, res) {
  const rows = db.prepare(
    "SELECT COALESCE(c.nome, 'Sem categoria') as categoria, COALESCE(SUM(oi.subtotal),0) as total " +
    "FROM order_items oi JOIN orders o ON o.id = oi.pedido_id " +
    "LEFT JOIN products p ON p.id = oi.produto_id LEFT JOIN categories c ON c.id = p.categoria_id " +
    "WHERE o.status <> 'CANCELADO' GROUP BY c.nome"
  ).all();
  res.json({ categorias: rows });
}
'@

# 7. admin-produtos.js com paginacao
New-File "public/js/admin-produtos.js" @'
let categorias = [];
let produtos = [];
let paginaAtual = 1;
let totalPaginas = 1;

async function carregarTudo() {
  try {
    const [cats, prods] = await Promise.all([
      adminFetch('/categorias/todas'),
      adminFetch('/produtos/admin/todos?pagina=' + paginaAtual + '&por_pagina=20')
    ]);
    categorias = cats.categorias;
    produtos = prods.produtos;
    totalPaginas = prods.total_paginas;
    renderTabela();
    renderPaginacao(prods.total);
  } catch (err) { toast(err.message, 'erro'); }
}

function renderTabela() {
  const tbody = document.getElementById('tbody-produtos');
  if (produtos.length === 0) { tbody.innerHTML = '<tr><td colspan="6" class="vazio">Nenhum produto ainda. Crie o primeiro!</td></tr>'; return; }
  tbody.innerHTML = produtos.map(p => {
    const thumb = p.imagem_url ? '<img src="' + p.imagem_url + '" alt="">' : 'DG';
    return '<tr>' +
      '<td><div class="celula-produto"><div class="thumb">' + thumb + '</div><div><strong>' + p.nome + '</strong>' + (p.descricao ? '<br><small style="color:#999">' + p.descricao.slice(0,50) + (p.descricao.length>50?'...':'') + '</small>' : '') + '</div></div></td>' +
      '<td>' + (p.categoria_nome || '-') + '</td>' +
      '<td><strong>' + fmtPreco(p.preco) + '</strong></td>' +
      '<td>' + (p.estoque < 5 ? '<span class="badge-status badge-estoque">' + p.estoque + '</span>' : p.estoque) + '</td>' +
      '<td><span class="badge-status ' + (p.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (p.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
      '<td><div class="acoes">' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + p.id + '" type="button">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + p.id + '" type="button">' + (p.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + p.id + '" type="button">Excluir</button>' +
      '</div></td></tr>';
  }).join('');

  tbody.querySelectorAll('[data-editar]').forEach(btn => btn.addEventListener('click', () => editar(Number(btn.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(btn => btn.addEventListener('click', () => toggleAtivo(Number(btn.dataset.toggle), btn)));
  tbody.querySelectorAll('[data-deletar]').forEach(btn => btn.addEventListener('click', () => deletar(Number(btn.dataset.deletar), btn)));
}

function renderPaginacao(total) {
  const cont = document.getElementById('paginacao');
  if (!cont) return;
  if (totalPaginas <= 1) { cont.innerHTML = ''; return; }
  cont.innerHTML =
    '<span class="pag-info">' + total + ' produto' + (total !== 1 ? 's' : '') + '</span>' +
    '<div class="pag-botoes">' +
    (paginaAtual > 1 ? '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="irParaPagina(' + (paginaAtual - 1) + ')" type="button">Anterior</button>' : '') +
    '<span class="pag-atual">Pagina ' + paginaAtual + ' de ' + totalPaginas + '</span>' +
    (paginaAtual < totalPaginas ? '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="irParaPagina(' + (paginaAtual + 1) + ')" type="button">Proxima</button>' : '') +
    '</div>';
}

function irParaPagina(p) {
  paginaAtual = p;
  carregarTudo();
  window.scrollTo({ top: 0, behavior: 'smooth' });
}
window.irParaPagina = irParaPagina;

function abrirFormulario(produto) {
  const sel = document.getElementById('form-categoria');
  sel.innerHTML = '<option value="">Sem categoria</option>' +
    categorias.map(c => '<option value="' + c.id + '">' + c.nome + '</option>').join('');

  if (produto) {
    document.getElementById('form-titulo').textContent = 'Editar produto';
    document.getElementById('form-id').value = produto.id;
    document.getElementById('form-nome').value = produto.nome;
    document.getElementById('form-descricao').value = produto.descricao || '';
    document.getElementById('form-preco').value = produto.preco;
    document.getElementById('form-estoque').value = produto.estoque;
    document.getElementById('form-categoria').value = produto.categoria_id || '';
    document.getElementById('form-ativo').checked = !!produto.ativo;
    document.getElementById('form-imagem').value = '';
    if (produto.imagem_url) {
      document.getElementById('preview-imagem').style.display = '';
      document.getElementById('preview-img').src = produto.imagem_url;
    } else {
      document.getElementById('preview-imagem').style.display = 'none';
    }
  } else {
    document.getElementById('form-titulo').textContent = 'Novo produto';
    document.getElementById('form-produto').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-ativo').checked = true;
    document.getElementById('preview-imagem').style.display = 'none';
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharFormulario() { document.getElementById('modal-form').classList.add('hidden'); }

async function editar(id) {
  const p = produtos.find(x => x.id === id);
  if (!p) return;
  try {
    const data = await adminFetch('/produtos/' + id);
    abrirFormulario(data.produto);
  } catch {
    abrirFormulario(p);
  }
}

async function toggleAtivo(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/produtos/' + id + '/ativo', { method: 'PATCH' });
    toast('Status alterado');
    await carregarTudo();
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir este produto? Essa acao nao pode ser desfeita.')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/produtos/' + id, { method: 'DELETE' });
    toast('Produto excluido');
    await carregarTudo();
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

window.abrirFormulario = abrirFormulario;
window.fecharFormulario = fecharFormulario;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('produtos');

  document.getElementById('form-produto').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const form = new FormData();
    form.append('nome', document.getElementById('form-nome').value.trim());
    form.append('descricao', document.getElementById('form-descricao').value.trim());
    form.append('preco', document.getElementById('form-preco').value);
    form.append('estoque', document.getElementById('form-estoque').value || 0);
    form.append('categoria_id', document.getElementById('form-categoria').value || '');
    form.append('ativo', document.getElementById('form-ativo').checked ? 1 : 0);
    const file = document.getElementById('form-imagem').files[0];
    if (file) form.append('imagem', file);

    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) {
        await adminFetch('/produtos/' + id, { method: 'PUT', body: form });
        toast('Produto atualizado');
      } else {
        await adminFetch('/produtos', { method: 'POST', body: form });
        toast('Produto criado');
      }
      fecharFormulario();
      await carregarTudo();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });

  document.getElementById('form-imagem').addEventListener('change', (e) => {
    const file = e.target.files[0];
    if (!file) { document.getElementById('preview-imagem').style.display = 'none'; return; }
    const url = URL.createObjectURL(file);
    document.getElementById('preview-img').src = url;
    document.getElementById('preview-imagem').style.display = '';
  });

  carregarTudo();
});
'@

# 8. admin-dashboard.js com filtro de periodo
New-File "public/js/admin-dashboard.js" @'
let chartVendas = null;
let chartTop = null;
let chartCats = null;

async function carregarDashboard(periodo) {
  try {
    const dias = periodo === 'hoje' ? 1 : (periodo === '7d' ? 7 : 30);
    const [kpis, vendas, top, cats] = await Promise.all([
      adminFetch('/admin/stats/kpis?periodo=' + periodo),
      adminFetch('/admin/stats/vendas-por-dia?dias=' + dias),
      adminFetch('/admin/stats/top-produtos?limit=5'),
      adminFetch('/admin/stats/por-categoria')
    ]);

    document.getElementById('kpi-pedidos').textContent = kpis.pedidos_hoje;
    document.getElementById('kpi-faturamento').textContent = fmtPreco(kpis.faturamento_hoje);
    document.getElementById('kpi-ticket').textContent = fmtPreco(kpis.ticket_medio);
    document.getElementById('kpi-andamento').textContent = kpis.em_andamento;

    const labelsDias = vendas.dias.length ? vendas.dias.map(d => {
      const p = d.dia.split('-');
      return p[2] + '/' + p[1];
    }) : ['Sem dados'];
    const dataVendas = vendas.dias.length ? vendas.dias.map(d => d.faturamento) : [0];

    if (chartVendas) {
      chartVendas.data.labels = labelsDias;
      chartVendas.data.datasets[0].data = dataVendas;
      chartVendas.update();
    } else {
      chartVendas = new Chart(document.getElementById('chart-vendas'), {
        type: 'line',
        data: {
          labels: labelsDias,
          datasets: [{
            label: 'Faturamento (R$)',
            data: dataVendas,
            borderColor: '#C9184A',
            backgroundColor: 'rgba(201,24,74,0.12)',
            fill: true, tension: 0.3, borderWidth: 3,
            pointBackgroundColor: '#C9184A', pointRadius: 5
          }]
        },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
      });
    }

    const labelsTop = top.produtos.length ? top.produtos.map(p => p.nome.length > 20 ? p.nome.slice(0,20) + '...' : p.nome) : ['Sem dados'];
    const dataTop = top.produtos.length ? top.produtos.map(p => p.quantidade) : [0];

    if (chartTop) {
      chartTop.data.labels = labelsTop;
      chartTop.data.datasets[0].data = dataTop;
      chartTop.update();
    } else {
      chartTop = new Chart(document.getElementById('chart-top'), {
        type: 'bar',
        data: {
          labels: labelsTop,
          datasets: [{ label: 'Quantidade vendida', data: dataTop, backgroundColor: '#E8892F', borderRadius: 8 }]
        },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
      });
    }

    const labelsCats = cats.categorias.length ? cats.categorias.map(c => c.categoria) : ['Sem dados'];
    const dataCats = cats.categorias.length ? cats.categorias.map(c => c.total) : [1];

    if (chartCats) {
      chartCats.data.labels = labelsCats;
      chartCats.data.datasets[0].data = dataCats;
      chartCats.update();
    } else {
      chartCats = new Chart(document.getElementById('chart-categorias'), {
        type: 'doughnut',
        data: {
          labels: labelsCats,
          datasets: [{
            data: dataCats,
            backgroundColor: ['#C9184A', '#E8892F', '#FFC43D', '#8B0F33', '#2FA36B', '#6E6E73']
          }]
        },
        options: { responsive: true, maintainAspectRatio: false }
      });
    }
  } catch (err) { toast(err.message, 'erro'); }
}

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('dashboard');

  const sel = document.getElementById('periodo');
  let periodo = localStorage.getItem('dash_periodo') || 'hoje';
  if (sel) {
    sel.value = periodo;
    sel.addEventListener('change', () => {
      periodo = sel.value;
      localStorage.setItem('dash_periodo', periodo);
      carregarDashboard(periodo);
    });
  }
  carregarDashboard(periodo);
});
'@

# 9. admin/index.html com select de periodo
New-File "public/admin/index.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Dashboard - Doce Gula Admin</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/admin.css">
</head>
<body>
  <div class="admin-layout">
    <aside id="sidebar"></aside>
    <main class="admin-main">
      <div class="admin-header">
        <div>
          <h1>Dashboard</h1>
          <p class="subtitulo">Visao geral da loja</p>
        </div>
        <div style="display:flex;gap:.5rem;align-items:center;flex-wrap:wrap">
          <select id="periodo" style="padding:.65rem 1rem;cursor:pointer;border:1px solid var(--borda);background:white;border-radius:10px;font-weight:600;font-size:.9rem;font-family:inherit">
            <option value="hoje">Hoje</option>
            <option value="7d">Ultimos 7 dias</option>
            <option value="30d">Ultimos 30 dias</option>
          </select>
          <button class="btn-admin btn-admin-sec" onclick="location.reload()" type="button">Atualizar</button>
        </div>
      </div>

      <div class="kpi-grid">
        <div class="kpi-card"><div class="kpi-label">Pedidos</div><div class="kpi-valor" id="kpi-pedidos">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Faturamento</div><div class="kpi-valor destaque" id="kpi-faturamento">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Ticket medio</div><div class="kpi-valor" id="kpi-ticket">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Em andamento</div><div class="kpi-valor" id="kpi-andamento">-</div></div>
      </div>

      <div class="chart-card">
        <h2>Faturamento no periodo</h2>
        <div class="chart-wrap"><canvas id="chart-vendas"></canvas></div>
      </div>

      <div style="display:grid;grid-template-columns:1fr;gap:1.5rem" class="charts-duplos">
        <div class="chart-card">
          <h2>Top 5 produtos</h2>
          <div class="chart-wrap"><canvas id="chart-top"></canvas></div>
        </div>
        <div class="chart-card">
          <h2>Vendas por categoria</h2>
          <div class="chart-wrap"><canvas id="chart-categorias"></canvas></div>
        </div>
      </div>
    </main>
  </div>
  <style>
    @media (min-width: 1024px) { .charts-duplos { grid-template-columns: 1fr 1fr !important; } }
  </style>

  <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>
  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-dashboard.js"></script>
</body>
</html>
'@

# 10. admin/produtos.html com container de paginacao
$produtosHtmlPath = Join-Path (Get-Location) "public\admin\produtos.html"
$produtosHtml = Get-Content $produtosHtmlPath -Raw
if (-not $produtosHtml.Contains('id="paginacao"')) {
    $produtosHtml = $produtosHtml.Replace(
        '<tbody id="tbody-produtos"><tr><td colspan="6" class="vazio">Carregando...</td></tr></tbody>
        </table>
      </div>',
        '<tbody id="tbody-produtos"><tr><td colspan="6" class="vazio">Carregando...</td></tr></tbody>
        </table>
        <div id="paginacao" class="paginacao"></div>
      </div>'
    )
    [System.IO.File]::WriteAllText($produtosHtmlPath, $produtosHtml, $utf8)
    Write-Host "OK  public/admin/produtos.html (paginacao container)" -ForegroundColor Green
}

# 11. admin-pedidos.js e admin-cozinha.js: por_pagina=500
$pedidosJsPath = Join-Path (Get-Location) "public\js\admin-pedidos.js"
$pedidosJs = Get-Content $pedidosJsPath -Raw
if ($pedidosJs.Contains("adminFetch('/pedidos')")) {
    $pedidosJs = $pedidosJs.Replace("adminFetch('/pedidos')", "adminFetch('/pedidos?por_pagina=500')")
    [System.IO.File]::WriteAllText($pedidosJsPath, $pedidosJs, $utf8)
    Write-Host "OK  public/js/admin-pedidos.js (por_pagina=500)" -ForegroundColor Green
}

$cozinhaJsPath = Join-Path (Get-Location) "public\js\admin-cozinha.js"
$cozinhaJs = Get-Content $cozinhaJsPath -Raw
if ($cozinhaJs.Contains("adminFetch('/pedidos')")) {
    $cozinhaJs = $cozinhaJs.Replace("adminFetch('/pedidos')", "adminFetch('/pedidos?por_pagina=500')")
    [System.IO.File]::WriteAllText($cozinhaJsPath, $cozinhaJs, $utf8)
    Write-Host "OK  public/js/admin-cozinha.js (por_pagina=500)" -ForegroundColor Green
}

# 12. CSS paginacao
$adminCssPath = Join-Path (Get-Location) "public\css\admin.css"
$cssAtual = Get-Content $adminCssPath -Raw
if (-not $cssAtual.Contains('.paginacao')) {
    $cssNovo = @'

/* === PAGINACAO === */
.paginacao {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
  padding: 1rem 1.25rem;
  background: white;
  border-top: 1px solid var(--borda);
  flex-wrap: wrap;
}
.pag-info { font-size: .85rem; color: var(--texto-sec); }
.pag-botoes { display: flex; align-items: center; gap: .5rem; flex-wrap: wrap; }
.pag-atual { font-size: .85rem; color: var(--texto); font-weight: 600; padding: 0 .75rem; }
'@
    [System.IO.File]::WriteAllText($adminCssPath, $cssAtual + $cssNovo, $utf8)
    Write-Host "OK  public/css/admin.css (paginacao)" -ForegroundColor Green
}

# 13. Testes
New-File "tests/api-p4.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Paginacao de produtos', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('endpoint retorna metadata de paginacao', async ({ request }) => {
    const r = await request.get('/api/produtos/admin/todos?pagina=1&por_pagina=5', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(typeof data.total).toBe('number');
    expect(data.pagina).toBe(1);
    expect(data.por_pagina).toBe(5);
    expect(typeof data.total_paginas).toBe('number');
    expect(Array.isArray(data.produtos)).toBeTruthy();
  });

  test('pagina 2 retorna produtos diferentes (se existir)', async ({ request }) => {
    const r1 = await request.get('/api/produtos/admin/todos?pagina=1&por_pagina=1', {
      headers: { Authorization: 'Bearer ' + token }
    });
    const d1 = await r1.json();
    if (d1.total_paginas < 2) { test.skip(); return; }

    const r2 = await request.get('/api/produtos/admin/todos?pagina=2&por_pagina=1', {
      headers: { Authorization: 'Bearer ' + token }
    });
    const d2 = await r2.json();
    expect(d1.produtos[0].id).not.toBe(d2.produtos[0].id);
  });
});

test.describe('Filtro de periodo no dashboard', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('kpis aceita periodo=hoje', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=hoje', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.periodo).toBe('hoje');
    expect(typeof data.pedidos_hoje).toBe('number');
    expect(typeof data.faturamento_hoje).toBe('number');
  });

  test('kpis aceita periodo=7d', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=7d', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).periodo).toBe('7d');
  });

  test('kpis aceita periodo=30d', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=30d', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).periodo).toBe('30d');
  });

  test('vendas-por-dia aceita dias=30', async ({ request }) => {
    const r = await request.get('/api/admin/stats/vendas-por-dia?dias=30', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.dias)).toBeTruthy();
  });
});

test.describe('Paginacao de pedidos (API)', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('retorna metadata de paginacao', async ({ request }) => {
    const r = await request.get('/api/pedidos?pagina=1&por_pagina=10', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(typeof data.total).toBe('number');
    expect(data.pagina).toBe(1);
    expect(data.por_pagina).toBe(10);
    expect(typeof data.total_paginas).toBe('number');
  });

  test('por_pagina=500 funciona para Kanban', async ({ request }) => {
    const r = await request.get('/api/pedidos?por_pagina=500', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.pedidos)).toBeTruthy();
  });
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Melhorias Parte 4 aplicadas!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Compressao de imagem (sharp): 800px max, qualidade 82%" -ForegroundColor White
Write-Host "  2. Paginacao de produtos (20/pagina) com UI" -ForegroundColor White
Write-Host "  3. Paginacao de pedidos na API (Kanban usa 500)" -ForegroundColor White
Write-Host "  4. Filtro de periodo no dashboard (Hoje/7d/30d)" -ForegroundColor White
Write-Host "  5. Testes: +7 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 58 passed)" -ForegroundColor Yellow
Write-Host "  3) Teste manual: dashboard, produtos com paginacao, upload de imagem" -ForegroundColor Yellow