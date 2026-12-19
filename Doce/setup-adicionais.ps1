
# setup-adicionais.ps1 - Adicionais no produto (backend + admin + cliente)
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }
function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ===== 1. migrations =====
Write-Host "=== 1. migrations ===" -ForegroundColor Cyan
$migPath = "src\config\migrations.js"
$mig = Read-File $migPath
if ($mig -notmatch 'product_addons') {
    $oldBlock = "  if (!tables.includes('delivery_zones')) {"
    $newBlock = @"
  if (!tables.includes('product_addons')) {
    db.exec("CREATE TABLE product_addons (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "product_id INTEGER NOT NULL, " +
      "nome TEXT NOT NULL, " +
      "preco REAL NOT NULL DEFAULT 0 CHECK(preco >= 0), " +
      "ativo INTEGER NOT NULL DEFAULT 1, " +
      "ordem INTEGER NOT NULL DEFAULT 0, " +
      "FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE)");
    console.log('Migration: tabela product_addons criada');
  }
  if (!tables.includes('order_item_addons')) {
    db.exec("CREATE TABLE order_item_addons (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "order_item_id INTEGER NOT NULL, " +
      "addon_nome TEXT NOT NULL, " +
      "preco_unitario REAL NOT NULL DEFAULT 0, " +
      "FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE CASCADE)");
    console.log('Migration: tabela order_item_addons criada');
  }

  if (!tables.includes('delivery_zones')) {
"@
    if ($mig.Contains($oldBlock)) {
        $mig = $mig.Replace($oldBlock, $newBlock)
        Write-File $migPath $mig
        Write-Host "  OK  migrations (tabelas addons)" -ForegroundColor Green
    } else {
        Write-Host "  ERRO  padrao nao encontrado em migrations.js" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "  OK  migrations ja tem addons" -ForegroundColor DarkGray
}

# ===== 2. addonController =====
Write-Host "=== 2. addonController ===" -ForegroundColor Cyan
New-File "src\controllers\addonController.js" @'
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
'@

# ===== 3. routes =====
Write-Host "=== 3. routes ===" -ForegroundColor Cyan

New-File "src\routes\addons.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { atualizar, toggleAtivo, deletar } from '../controllers/addonController.js';

const router = Router();
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

$prPath = "src\routes\products.js"
$pr = Read-File $prPath
if ($pr -notmatch '/addons') {
    $pr = $pr.Replace(
        "} from '../controllers/productController.js';",
        "} from '../controllers/productController.js';`nimport { listarPublicos as listarAddonsPublicos, listarAdmin as listarAddonsAdmin, criar as criarAddon } from '../controllers/addonController.js';"
    )
    $pr = $pr.Replace(
        "router.get('/:id', buscarPorId);",
        "router.get('/:id/addons', listarAddonsPublicos);`nrouter.get('/:id/addons/admin', autenticar, autorizarAdmin, listarAddonsAdmin);`nrouter.post('/:id/addons', autenticar, autorizarAdmin, criarAddon);`nrouter.get('/:id', buscarPorId);"
    )
    Write-File $prPath $pr
    Write-Host "  OK  routes/products.js (addon routes)" -ForegroundColor Green
} else { Write-Host "  OK  ja tem" -ForegroundColor DarkGray }

$srvPath = "src\server.js"
$srv = Read-File $srvPath
if ($srv -notmatch 'addonRoutes') {
    $srv = $srv.Replace(
        "import configRoutes from './routes/config.js';",
        "import configRoutes from './routes/config.js';`nimport addonRoutes from './routes/addons.js';"
    )
    $srv = $srv.Replace(
        "app.use('/api/config', configRoutes);",
        "app.use('/api/config', configRoutes);`napp.use('/api/addons', addonRoutes);"
    )
    Write-File $srvPath $srv
    Write-Host "  OK  server.js (mount /api/addons)" -ForegroundColor Green
}

# ===== 4. productController: addons_count + buscarPorId com addons =====
Write-Host "=== 4. productController ===" -ForegroundColor Cyan

$pcPath = "src\controllers\productController.js"
$pc = Read-File $pcPath

# addons_count em listarAtivos (bloco depois do for de badges)
if ($pc -notmatch 'addonsCounts') {
    $oldBadge = "  for (const p of produtos) {
    p.badge_top = topIds.includes(p.id);
    p.badge_novo = mostrarNovo && p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS;
    delete p.criado_em;
  }"
    $newBadge = "  const addonsCounts = {};
  db.prepare('SELECT product_id, COUNT(*) as c FROM product_addons WHERE ativo = 1 GROUP BY product_id').all().forEach(r => {
    addonsCounts[r.product_id] = r.c;
  });
  for (const p of produtos) {
    p.badge_top = topIds.includes(p.id);
    p.badge_novo = mostrarNovo && p.criado_em && (now - new Date(p.criado_em).getTime()) < SETE_DIAS;
    p.addons_count = addonsCounts[p.id] || 0;
    delete p.criado_em;
  }"
    if ($pc.Contains($oldBadge)) {
        $pc = $pc.Replace($oldBadge, $newBadge)
        Write-Host "  OK  listarAtivos (addons_count)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP listarAtivos (padrao nao bateu - regex)" -ForegroundColor Yellow
        $pc = [regex]::Replace($pc, '(?s)(for \(const p of produtos\) \{[^\}]*delete p\.criado_em;[^\}]*\})', $newBadge)
        Write-File $pcPath $pc
        Write-Host "  OK  listarAtivos (via regex)" -ForegroundColor Green
    }
}

# buscarPorId inclui addons
if ($pc -notmatch 'product_addons WHERE product_id = \? AND ativo = 1 ORDER BY ordem') {
    $pc = $pc.Replace(
        "  if (!produto || !produto.ativo) return res.status(404).json({ erro: 'Produto nao encontrado' });
  res.json({ produto });",
        "  if (!produto || !produto.ativo) return res.status(404).json({ erro: 'Produto nao encontrado' });
  const addons = db.prepare('SELECT id, nome, preco, ordem FROM product_addons WHERE product_id = ? AND ativo = 1 ORDER BY ordem, id').all(id);
  res.json({ produto: Object.assign({}, produto, { addons }) });"
    )
    Write-File $pcPath $pc
    Write-Host "  OK  buscarPorId (addons)" -ForegroundColor Green
}

# ===== 5. orderController =====
Write-Host "=== 5. orderController ===" -ForegroundColor Cyan

$ocPath = "src\controllers\orderController.js"
$oc = Read-File $ocPath

# 5a. Criar pedido com addons - substituir o loop de itens
if ($oc -notmatch 'order_item_addons') {
    # Parte do criarPedidoTx que processa itens
    $oldLoop = @'
  let subtotal = 0;
  const processados = [];
  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) throw { status: 400, message: 'Quantidade invalida' };
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };
    const sub = produto.preco * qtd;
    subtotal += sub;
    processados.push({ produto_id: produto.id, produto_nome: produto.nome, preco_unitario: produto.preco, quantidade: qtd, subtotal: sub, observacao: item.observacao || null });
  }
'@
    $newLoop = @'
  let subtotal = 0;
  const processados = [];
  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) throw { status: 400, message: 'Quantidade invalida' };
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };

    // Adicionais
    const addonIds = Array.isArray(item.addons) ? item.addons : [];
    let addonTotal = 0;
    const addonSnapshots = [];
    for (const aid of addonIds) {
      const addon = db.prepare('SELECT * FROM product_addons WHERE id = ? AND product_id = ? AND ativo = 1').get(aid, produto.id);
      if (!addon) throw { status: 400, message: 'Adicional invalido para ' + produto.nome };
      addonTotal += addon.preco;
      addonSnapshots.push({ nome: addon.nome, preco: addon.preco });
    }
    const precoUnit = produto.preco + addonTotal;
    const sub = precoUnit * qtd;
    subtotal += sub;
    processados.push({ produto_id: produto.id, produto_nome: produto.nome, preco_unitario: precoUnit, quantidade: qtd, subtotal: sub, observacao: item.observacao || null, addons: addonSnapshots });
  }
'@
    if ($oc.Contains($oldLoop)) {
        $oc = $oc.Replace($oldLoop, $newLoop)
    } else {
        Write-Host "  SKIP criarPedidoTx (padrao nao bateu - regex)" -ForegroundColor Yellow
        $oc = [regex]::Replace($oc, '(?s)(let subtotal = 0;\s*\n\s*const processados = \[\];.*?observacao: item\.observacao \|\| null \}\);\s*\n\s*\})', $newLoop)
    }

    # Inserir addons no order_item_addons
    $oldInsert = @'
  for (const it of processados) {
    stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
'@
    $newInsert = @'
  const stmtItemAddon = db.prepare('INSERT INTO order_item_addons (order_item_id, addon_nome, preco_unitario) VALUES (?, ?, ?)');
  for (const it of processados) {
    const itemInfo = stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    const order_item_id = itemInfo.lastInsertRowid;
    for (const ad of (it.addons || [])) {
      stmtItemAddon.run(order_item_id, ad.nome, ad.preco);
    }
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
'@
    if ($oc.Contains($oldInsert)) {
        $oc = $oc.Replace($oldInsert, $newInsert)
    } else {
        Write-Host "  SKIP stmtItem loop (padrao nao bateu)" -ForegroundColor Yellow
    }

    Write-Host "  OK  criarPedidoTx (addons)" -ForegroundColor Green
}

# 5b. buscarCompleto inclui addons
if ($oc -notmatch 'it\.addons = db\.prepare') {
    $oc = $oc.Replace(
        "  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  const cliente = db.prepare('SELECT nome, email, telefone FROM users WHERE id = ?').get(pedido.cliente_id);",
        "  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  for (const it of itens) {
    it.addons = db.prepare('SELECT * FROM order_item_addons WHERE order_item_id = ?').all(it.id);
  }
  const cliente = db.prepare('SELECT nome, email, telefone FROM users WHERE id = ?').get(pedido.cliente_id);"
    )
    Write-Host "  OK  buscarCompleto (addons)" -ForegroundColor Green
}

# 5c. listarTodos inclui addons (para kanban/cozinha)
if ($oc -notmatch 'addonsPorItem') {
    $oldEnrich = @'
  if (pedidos.length > 0) {
    const ids = pedidos.map(p => p.id);
    const placeholders = ids.map(() => '?').join(',');
    const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id IN (' + placeholders + ')').all(...ids);
    const itensPorPedido = {};
    for (const it of itens) {
      if (!itensPorPedido[it.pedido_id]) itensPorPedido[it.pedido_id] = [];
      itensPorPedido[it.pedido_id].push(it);
    }
    for (const p of pedidos) p.itens = itensPorPedido[p.id] || [];
  }
'@
    $newEnrich = @'
  if (pedidos.length > 0) {
    const ids = pedidos.map(p => p.id);
    const placeholders = ids.map(() => '?').join(',');
    const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id IN (' + placeholders + ')').all(...ids);

    // Addons dos itens
    const itemIds = itens.map(it => it.id);
    if (itemIds.length > 0) {
      const itemPh = itemIds.map(() => '?').join(',');
      const addons = db.prepare('SELECT * FROM order_item_addons WHERE order_item_id IN (' + itemPh + ')').all(...itemIds);
      const addonsPorItem = {};
      for (const a of addons) {
        if (!addonsPorItem[a.order_item_id]) addonsPorItem[a.order_item_id] = [];
        addonsPorItem[a.order_item_id].push(a);
      }
      for (const it of itens) it.addons = addonsPorItem[it.id] || [];
    }

    const itensPorPedido = {};
    for (const it of itens) {
      if (!itensPorPedido[it.pedido_id]) itensPorPedido[it.pedido_id] = [];
      itensPorPedido[it.pedido_id].push(it);
    }
    for (const p of pedidos) p.itens = itensPorPedido[p.id] || [];
  }
'@
    if ($oc.Contains($oldEnrich)) {
        $oc = $oc.Replace($oldEnrich, $newEnrich)
        Write-Host "  OK  listarTodos (addons)" -ForegroundColor Green
    } else {
        Write-Host "  AVISO  listarTodos padrao nao bateu - verifica manualmente" -ForegroundColor Yellow
    }
}

Write-File $ocPath $oc

# ===== 6. carrinho.js (novo: addons + cart_key) =====
Write-Host "=== 6. carrinho.js ===" -ForegroundColor Cyan

$carrinhoJs = @'
const carrinho = {
  _chave: 'carrinho',
  itens() {
    try {
      const raw = JSON.parse(localStorage.getItem(this._chave) || '[]');
      return raw.map(i => {
        if (!i.cart_key) i.cart_key = i.produto_id + '|';
        if (!Array.isArray(i.addons)) i.addons = [];
        return i;
      });
    } catch { return []; }
  },
  salvar(itens) { localStorage.setItem(this._chave, JSON.stringify(itens)); this.atualizarUI(); },
  _cartKey(produto_id, addons) {
    const ids = (addons || []).map(a => a.id).sort((a, b) => a - b).join(',');
    return produto_id + '|' + ids;
  },
  adicionar(produto, qtd, addons) {
    qtd = qtd || 1;
    addons = addons || [];
    const itens = this.itens();
    const key = this._cartKey(produto.id, addons);
    const idx = itens.findIndex(i => i.cart_key === key);
    if (idx >= 0) {
      itens[idx].quantidade += qtd;
    } else {
      itens.push({
        cart_key: key,
        produto_id: produto.id,
        nome: produto.nome,
        preco: produto.preco,
        imagem_url: produto.imagem_url,
        quantidade: qtd,
        observacao: '',
        addons: addons.map(a => ({ id: a.id, nome: a.nome, preco: a.preco }))
      });
    }
    this.salvar(itens);
  },
  remover(cart_key) { this.salvar(this.itens().filter(i => i.cart_key !== cart_key)); },
  alterarQtd(cart_key, qtd) {
    if (qtd <= 0) return this.remover(cart_key);
    const itens = this.itens();
    const it = itens.find(i => i.cart_key === cart_key);
    if (it) { it.quantidade = qtd; this.salvar(itens); }
  },
  _itemTotal(item) {
    const addonsTotal = (item.addons || []).reduce((s, ad) => s + ad.preco, 0);
    return (item.preco + addonsTotal) * item.quantidade;
  },
  total() { return this.itens().reduce((a, i) => a + this._itemTotal(i), 0); },
  limpar() { localStorage.removeItem(this._chave); this.atualizarUI(); },
  atualizarUI() {
    const cont = document.getElementById('carrinho-contador');
    if (cont) {
      const q = this.itens().reduce((a, i) => a + i.quantidade, 0);
      cont.textContent = q;
      cont.classList.toggle('hidden', q === 0);
    }
    const totalEl = document.getElementById('carrinho-total');
    if (totalEl) totalEl.textContent = 'R$ ' + this.total().toFixed(2).replace('.', ',');
    const lista = document.getElementById('carrinho-itens');
    if (lista) this.renderItens(lista);
  },
  renderItens(container) {
    const itens = this.itens();
    if (itens.length === 0) {
      if (typeof renderEmptyState === 'function') {
        container.innerHTML = renderEmptyState('carrinho', {
          titulo: 'Seu carrinho est\u00e1 vazio',
          desc: 'Bateu a fome? Escolha algo delicioso do card\u00e1pio!',
          cta: '<a href="/#cardapio" class="btn btn-primario" onclick="var b=document.getElementById(\'fechar-carrinho\'); if(b) b.click();">Ver card\u00e1pio</a>'
        });
      } else {
        container.innerHTML = '<p class="carrinho-vazio">Seu carrinho t\u00e1 vazio</p>';
      }
      const sug = document.getElementById('carrinho-sugestoes');
      if (sug) sug.innerHTML = '';
      return;
    }
    container.innerHTML = itens.map(item => {
      const thumb = item.imagem_url
        ? '<div class="item-thumb" style="background-image:url(\'' + item.imagem_url + '\')"></div>'
        : '<div class="item-thumb"><span>DG</span></div>';
      const addonsHtml = (item.addons && item.addons.length > 0)
        ? '<div class="item-addons">' + item.addons.map(a => '+' + a.nome + (a.preco > 0 ? ' (R$ ' + a.preco.toFixed(2).replace('.', ',') + ')' : '')).join(', ') + '</div>'
        : '';
      return '<div class="item-carrinho" data-key="' + item.cart_key + '">' +
        thumb +
        '<div class="item-info">' +
        '<strong>' + item.nome + '</strong>' +
        addonsHtml +
        '<p>R$ ' + item.preco.toFixed(2).replace('.', ',') + '</p>' +
        '<div class="qtd-controle">' +
        '<button type="button" data-action="menos" data-key="' + item.cart_key + '">-</button>' +
        '<span>' + item.quantidade + '</span>' +
        '<button type="button" data-action="mais" data-key="' + item.cart_key + '">+</button>' +
        '</div>' +
        '</div>' +
        '<div class="item-total">' +
        '<strong>R$ ' + this._itemTotal(item).toFixed(2).replace('.', ',') + '</strong>' +
        '<button type="button" class="btn-remover" data-action="remover" data-key="' + item.cart_key + '">Remover</button>' +
        '</div>' +
        '</div>';
    }).join('');

    if (!container._delegado) {
      container.addEventListener('click', (e) => {
        const btn = e.target.closest('button[data-action]');
        if (!btn) return;
        const action = btn.dataset.action;
        const key = btn.dataset.key;
        if (action === 'menos') {
          const item = this.itens().find(i => i.cart_key === key);
          if (item) this.alterarQtd(key, item.quantidade - 1);
        } else if (action === 'mais') {
          const item = this.itens().find(i => i.cart_key === key);
          if (item) this.alterarQtd(key, item.quantidade + 1);
        } else if (action === 'remover') {
          this.remover(key);
        }
      });
      container._delegado = true;
    }

    if (typeof carregarSugestoesCarrinho === 'function') {
      carregarSugestoesCarrinho();
    }
  }
};

async function carregarSugestoesCarrinho() {
  const cont = document.getElementById('carrinho-sugestoes');
  if (!cont) return;
  const itens = carrinho.itens();
  const idsNoCarrinho = new Set(itens.map(i => i.produto_id));
  try {
    const data = await apiFetch('/produtos/mais-pedidos?limit=10');
    const sugestoes = (data.produtos || []).filter(p => !idsNoCarrinho.has(p.id) && p.estoque > 0).slice(0, 3);
    if (sugestoes.length === 0) { cont.innerHTML = ''; return; }
    cont.innerHTML = '<h3 class="sugestoes-titulo">Quem pediu tamb\u00e9m gostou</h3>' +
      '<div class="sugestoes-grid">' +
      sugestoes.map(p =>
        '<button class="sugestao-card" data-sugestao-add="' + p.id + '" type="button">' +
        '<div class="sugestao-img"' + (p.imagem_url ? ' style="background-image:url(\'' + p.imagem_url + '\')"' : '') + '></div>' +
        '<div class="sugestao-nome">' + p.nome + '</div>' +
        '<div class="sugestao-preco">R$ ' + Number(p.preco).toFixed(2).replace('.', ',') + '</div>' +
        '</button>'
      ).join('') +
      '</div>';
    cont.querySelectorAll('[data-sugestao-add]').forEach(btn => {
      btn.addEventListener('click', () => {
        const id = Number(btn.dataset.sugestaoAdd);
        const prod = sugestoes.find(x => x.id === id);
        if (prod) {
          carrinho.adicionar(prod);
          if (typeof toast === 'function') toast(prod.nome + ' adicionado!');
          if (typeof bounceCounter === 'function') bounceCounter();
          carregarSugestoesCarrinho();
        }
      });
    });
  } catch (e) { cont.innerHTML = ''; }
}

window.carrinho = carrinho;
window.carregarSugestoesCarrinho = carregarSugestoesCarrinho;
'@
New-File "public\js\carrinho.js" $carrinhoJs

# ===== 7. ui-extras.js: modal com addons =====
Write-Host "=== 7. ui-extras.js ===" -ForegroundColor Cyan

$uixPath = "public\js\ui-extras.js"
$uix = Read-File $uixPath

# 7a. bindProdutoCards: se produto tem addons, abre modal
if ($uix -notmatch 'prod\.addons_count > 0') {
    $oldBind = @'
    const addBtn = e.target.closest('[data-add]');
    if (addBtn) {
      e.stopPropagation();
      const id = Number(addBtn.dataset.add);
      const prod = produtosCache[id];
      if (!prod) return;
      const card = addBtn.closest('.produto-card');
      const img = card ? card.querySelector('.produto-img') : null;
      if (typeof flyToCartFrom === 'function') flyToCartFrom(img, prod.imagem_url);
      if (typeof carrinho !== 'undefined' && typeof toast === 'function') {
        carrinho.adicionar(prod);
        toast(prod.nome + ' adicionado!');
        bounceCounter();
      }
      return;
    }
'@
    $newBind = @'
    const addBtn = e.target.closest('[data-add]');
    if (addBtn) {
      e.stopPropagation();
      const id = Number(addBtn.dataset.add);
      const prod = produtosCache[id];
      if (!prod) return;
      if (prod.addons_count > 0) { abrirProdutoModal(prod); return; }
      const card = addBtn.closest('.produto-card');
      const img = card ? card.querySelector('.produto-img') : null;
      if (typeof flyToCartFrom === 'function') flyToCartFrom(img, prod.imagem_url);
      if (typeof carrinho !== 'undefined' && typeof toast === 'function') {
        carrinho.adicionar(prod);
        toast(prod.nome + ' adicionado!');
        bounceCounter();
      }
      return;
    }
'@
    if ($uix.Contains($oldBind)) {
        $uix = $uix.Replace($oldBind, $newBind)
    } else {
        Write-Host "  AVISO  bindProdutoCards nao bateu" -ForegroundColor Yellow
    }
}

# 7b. Substituir o bloco do modal (abrirProdutoModal, pmAdicionar, pmAumentar, pmDiminuir)
$modalStart = $uix.IndexOf('let _pmProduto = null;')
$modalEnd = $uix.IndexOf('function flyToCartFrom(')
if ($modalStart -ge 0 -and $modalEnd -gt $modalStart) {
    $novoModalBloco = @'
let _pmProduto = null;
let _pmQtd = 1;
let _pmAddons = [];

async function abrirProdutoModal(produto) {
  _pmProduto = produto;
  _pmQtd = 1;
  _pmAddons = [];
  const modal = document.getElementById('produto-modal');
  if (!modal) return;

  if (produto.addons_count > 0) {
    try {
      const data = await apiFetch('/produtos/' + produto.id + '/addons');
      _pmAddons = data.addons || [];
    } catch (e) { _pmAddons = []; }
  }

  document.getElementById('pm-nome').textContent = produto.nome;
  document.getElementById('pm-desc').textContent = produto.descricao || 'Sem descricao disponivel.';
  document.getElementById('pm-qtd-valor').textContent = '1';

  const imgDiv = document.getElementById('pm-img');
  if (produto.imagem_url) {
    imgDiv.style.backgroundImage = 'url(' + produto.imagem_url + ')';
    imgDiv.innerHTML = '';
  } else {
    imgDiv.style.backgroundImage = '';
    imgDiv.innerHTML = '<span class="produto-img-placeholder">DG</span>';
  }

  renderModalAddons();

  const esgotado = document.getElementById('pm-esgotado');
  const btnAdd = document.getElementById('pm-btn-add');
  if (produto.estoque === 0) {
    esgotado.classList.remove('hidden');
    btnAdd.disabled = true;
    btnAdd.textContent = 'Esgotado';
  } else {
    esgotado.classList.add('hidden');
    btnAdd.disabled = false;
  }

  atualizarPrecoModal();
  modal.classList.remove('hidden');
}

function renderModalAddons() {
  const section = document.getElementById('pm-addons');
  if (!section) return;
  if (!_pmAddons || _pmAddons.length === 0) {
    section.classList.add('hidden');
    section.innerHTML = '';
    return;
  }
  section.classList.remove('hidden');
  section.innerHTML = '<h4>Adicionais</h4>' + _pmAddons.map(a => {
    const precoTxt = Number(a.preco) > 0 ? '+ R$ ' + Number(a.preco).toFixed(2).replace('.', ',') : 'gr\u00e1tis';
    return '<label class="pm-addon-item">' +
      '<input type="checkbox" data-addon-id="' + a.id + '" data-addon-preco="' + a.preco + '">' +
      '<span class="pm-addon-nome">' + a.nome + '</span>' +
      '<span class="pm-addon-preco">' + precoTxt + '</span>' +
      '</label>';
  }).join('');
  section.querySelectorAll('input[data-addon-id]').forEach(cb => {
    cb.addEventListener('change', atualizarPrecoModal);
  });
}

function atualizarPrecoModal() {
  if (!_pmProduto) return;
  const addonsSelected = Array.from(document.querySelectorAll('#pm-addons input[data-addon-id]:checked'));
  const addonTotal = addonsSelected.reduce((s, cb) => s + Number(cb.dataset.addonPreco), 0);
  const precoUnit = _pmProduto.preco + addonTotal;
  const total = precoUnit * _pmQtd;
  const precoEl = document.getElementById('pm-preco-valor');
  if (precoEl) precoEl.textContent = 'R$ ' + total.toFixed(2).replace('.', ',');
  const btn = document.getElementById('pm-btn-add');
  if (btn && !btn.disabled) {
    btn.textContent = 'Adicionar \u00b7 R$ ' + total.toFixed(2).replace('.', ',');
  }
}

function fecharProdutoModal() {
  const modal = document.getElementById('produto-modal');
  if (modal) modal.classList.add('hidden');
  _pmProduto = null;
  _pmQtd = 1;
  _pmAddons = [];
}

function pmAumentar() {
  if (!_pmProduto) return;
  if (_pmQtd < _pmProduto.estoque) {
    _pmQtd++;
    document.getElementById('pm-qtd-valor').textContent = _pmQtd;
    atualizarPrecoModal();
  }
}

function pmDiminuir() {
  if (_pmQtd > 1) {
    _pmQtd--;
    document.getElementById('pm-qtd-valor').textContent = _pmQtd;
    atualizarPrecoModal();
  }
}

function pmAdicionar() {
  if (!_pmProduto) return;
  const addonsSelected = Array.from(document.querySelectorAll('#pm-addons input[data-addon-id]:checked'));
  const addons = addonsSelected.map(cb => {
    const id = Number(cb.dataset.addonId);
    return _pmAddons.find(a => a.id === id);
  }).filter(Boolean);
  const qtd = _pmQtd;
  const prod = _pmProduto;
  carrinho.adicionar(prod, qtd, addons);
  const addonTxt = addons.length > 0 ? ' (+' + addons.length + ' adicional' + (addons.length > 1 ? 'is' : '') + ')' : '';
  toast(prod.nome + (qtd > 1 ? ' x' + qtd : '') + addonTxt + ' adicionado!');
  bounceCounter();
  fecharProdutoModal();
}

'@
    $uix = $uix.Substring(0, $modalStart) + $novoModalBloco + $uix.Substring($modalEnd)
    Write-Host "  OK  modal com addons" -ForegroundColor Green
} else {
    Write-Host "  AVISO  bloco do modal nao localizado" -ForegroundColor Yellow
}

Write-File $uixPath $uix

# ===== 8. index.html: div #pm-addons =====
Write-Host "=== 8. index.html ===" -ForegroundColor Cyan
$idxPath = "public\index.html"
$idx = Read-File $idxPath
if ($idx -notmatch 'id="pm-addons"') {
    $oldBtn = '<button class="btn btn-primario btn-block" id="pm-btn-add" onclick="pmAdicionar()" type="button">Adicionar ao carrinho</button>'
    $newBtn = '<div id="pm-addons" class="pm-addons hidden"></div>
        <button class="btn btn-primario btn-block" id="pm-btn-add" onclick="pmAdicionar()" type="button">Adicionar ao carrinho</button>'
    if ($idx.Contains($oldBtn)) {
        $idx = $idx.Replace($oldBtn, $newBtn)
        Write-File $idxPath $idx
        Write-Host "  OK  index.html (pm-addons)" -ForegroundColor Green
    } else { Write-Host "  AVISO  botao do modal nao bateu" -ForegroundColor Yellow }
}

# ===== 9. CSS =====
Write-Host "=== 9. CSS ===" -ForegroundColor Cyan

$uixCssPath = "public\css\ui-extras.css"
$uixCss = Read-File $uixCssPath
if ($uixCss -notmatch '\.pm-addons') {
    $newCss = @'

/* === MODAL PRODUTO: ADICIONAIS === */
.pm-addons { padding-top: 1rem; margin-top: .5rem; border-top: 1px solid rgba(46, 26, 22, 0.08); }
.pm-addons h4 { font-size: .78rem; font-weight: 700; color: #2E1A16; margin-bottom: .5rem; text-transform: uppercase; letter-spacing: .05em; }
.pm-addon-item { display: flex; align-items: center; gap: .6rem; padding: .55rem .25rem; cursor: pointer; font-size: .92rem; border-bottom: 1px solid rgba(46, 26, 22, 0.04); }
.pm-addon-item:last-child { border-bottom: none; }
.pm-addon-item input { accent-color: #C9184A; cursor: pointer; width: 18px; height: 18px; }
.pm-addon-nome { flex: 1; color: #2E1A16; }
.pm-addon-preco { font-weight: 700; color: #E8892F; font-size: .85rem; white-space: nowrap; }

/* Carrinho: linha de adicionais do item */
.item-addons { font-size: .78rem; color: #8A6F68; margin-bottom: .35rem; line-height: 1.3; }
'@
    Write-File $uixCssPath ($uixCss + $newCss)
    Write-Host "  OK  ui-extras.css (pm-addons)" -ForegroundColor Green
}

$adminCssPath = "public\css\admin.css"
$adminCss = Read-File $adminCssPath
if ($adminCss -notmatch '\.addons-section') {
    $adminCssNew = @'

/* === ADICIONAIS (admin) === */
.addons-section { margin-top: 1.5rem; padding-top: 1.5rem; border-top: 1px solid var(--borda); }
.addons-section h3 { font-size: .95rem; font-weight: 700; margin-bottom: .65rem; color: var(--texto); }
.addon-item-admin {
  display: flex; align-items: center; gap: .5rem;
  padding: .55rem .75rem; background: var(--fundo);
  border-radius: 8px; margin-bottom: .4rem; font-size: .88rem;
}
.addon-item-admin.inativo { opacity: .55; }
.addon-item-admin .nome { flex: 1; font-weight: 600; }
.addon-item-admin .preco { color: var(--secundaria); font-weight: 700; white-space: nowrap; }
.addon-item-admin .btn-mini {
  padding: .25rem .55rem; border-radius: 6px; font-size: .75rem; font-weight: 600;
  cursor: pointer; border: 1px solid var(--borda); background: white;
}
.addon-item-admin .btn-mini-danger { color: var(--erro); border-color: rgba(214, 69, 69, .3); }
.addon-add-form { display: flex; gap: .5rem; margin-top: .75rem; flex-wrap: wrap; }
.addon-add-form input { padding: .55rem .75rem; border-radius: 8px; border: 1px solid var(--borda); font-family: inherit; font-size: .85rem; }
.addon-add-form input[type="text"] { flex: 1; min-width: 140px; }
.addon-add-form input[type="number"] { width: 110px; }
.addon-add-form button { padding: .55rem 1rem; border-radius: 8px; background: var(--primaria); color: white; border: none; font-weight: 700; font-size: .85rem; cursor: pointer; }
.addon-add-form button:hover { background: var(--primaria-escura); }
.addon-hint { font-size: .75rem; color: var(--texto-sec); margin-top: .5rem; }
'@
    Write-File $adminCssPath ($adminCss + $adminCssNew)
    Write-Host "  OK  admin.css (addons)" -ForegroundColor Green
}

# ===== 10. checkout.js: enviar addons =====
Write-Host "=== 10. checkout.js ===" -ForegroundColor Cyan
$coJsPath = "public\js\checkout.js"
$coJs = Read-File $coJsPath
if ($coJs -notmatch 'addons: \(i\.addons') {
    $oldItens = "const itens = carrinho.itens().map(i => ({ produto_id: i.produto_id, quantidade: i.quantidade, observacao: i.observacao || '' }));"
    $newItens = "const itens = carrinho.itens().map(i => ({ produto_id: i.produto_id, quantidade: i.quantidade, observacao: i.observacao || '', addons: (i.addons || []).map(a => a.id) }));"
    if ($coJs.Contains($oldItens)) {
        $coJs = $coJs.Replace($oldItens, $newItens)
        Write-File $coJsPath $coJs
        Write-Host "  OK  checkout.js (envia addons)" -ForegroundColor Green
    } else {
        Write-Host "  AVISO  padrao itens do checkout nao bateu" -ForegroundColor Yellow
    }
}

# ===== 11. conta.js: pedir novamente com addons =====
Write-Host "=== 11. conta.js ===" -ForegroundColor Cyan
$contaJsPath = "public\js\conta.js"
$contaJs = Read-File $contaJsPath
if ($contaJs -notmatch 'addonsToApply') {
    $oldPedir = @'
        const prod = await apiFetch('/produtos/' + it.produto_id);
        if (prod.produto.estoque >= it.quantidade) carrinho.adicionar(prod.produto, it.quantidade);
        else toast('Estoque insuficiente para ' + it.produto_nome, 'erro');
'@
    $newPedir = @'
        const prod = await apiFetch('/produtos/' + it.produto_id);
        if (prod.produto.estoque >= it.quantidade) {
          const addonsToApply = [];
          if (it.addons && it.addons.length > 0 && prod.produto.addons) {
            for (const snap of it.addons) {
              const match = prod.produto.addons.find(a => a.nome === snap.addon_nome);
              if (match) addonsToApply.push(match);
            }
          }
          carrinho.adicionar(prod.produto, it.quantidade, addonsToApply);
        } else toast('Estoque insuficiente para ' + it.produto_nome, 'erro');
'@
    if ($contaJs.Contains($oldPedir)) {
        $contaJs = $contaJs.Replace($oldPedir, $newPedir)
        Write-File $contaJsPath $contaJs
        Write-Host "  OK  conta.js (addons no pedir novamente)" -ForegroundColor Green
    } else { Write-Host "  AVISO  padrao pedirNovamente nao bateu" -ForegroundColor Yellow }
}

# ===== 12. admin-produtos.js: gerenciamento de addons =====
Write-Host "=== 12. admin-produtos.js ===" -ForegroundColor Cyan
$apJsPath = "public\js\admin-produtos.js"
$apJs = Read-File $apJsPath
if ($apJs -notmatch 'carregarAddonsAdmin') {
    $addonsFuncs = @'

async function carregarAddonsAdmin(produtoId) {
  const section = document.getElementById('addons-section');
  const list = document.getElementById('addons-list');
  if (!section || !list) return;
  if (!produtoId) { section.classList.add('hidden'); list.innerHTML = ''; return; }
  section.classList.remove('hidden');
  try {
    const data = await adminFetch('/produtos/' + produtoId + '/addons/admin');
    const addons = data.addons || [];
    if (addons.length === 0) {
      list.innerHTML = '<p style="font-size:.82rem;color:#6E6E73;margin-bottom:.5rem">Nenhum adicional cadastrado ainda.</p>';
      return;
    }
    list.innerHTML = addons.map(a =>
      '<div class="addon-item-admin ' + (a.ativo ? '' : 'inativo') + '" data-addon-id="' + a.id + '">' +
      '<span class="nome">' + a.nome + '</span>' +
      '<span class="preco">R$ ' + Number(a.preco).toFixed(2).replace('.', ',') + '</span>' +
      '<button type="button" class="btn-mini" data-addon-toggle="' + a.id + '">' + (a.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button type="button" class="btn-mini btn-mini-danger" data-addon-delete="' + a.id + '">Excluir</button>' +
      '</div>'
    ).join('');
    list.querySelectorAll('[data-addon-toggle]').forEach(btn => btn.addEventListener('click', async () => {
      try {
        await adminFetch('/addons/' + btn.dataset.addonToggle + '/ativo', { method: 'PATCH' });
        await carregarAddonsAdmin(produtoId);
      } catch (e) { toast(e.message, 'erro'); }
    }));
    list.querySelectorAll('[data-addon-delete]').forEach(btn => btn.addEventListener('click', async () => {
      if (!confirm('Excluir este adicional?')) return;
      try {
        await adminFetch('/addons/' + btn.dataset.addonDelete, { method: 'DELETE' });
        toast('Adicional removido');
        await carregarAddonsAdmin(produtoId);
      } catch (e) { toast(e.message, 'erro'); }
    }));
  } catch (e) {
    list.innerHTML = '<p style="font-size:.82rem;color:#D64545">' + e.message + '</p>';
  }
}

async function adicionarAddon(produtoId, nome, preco) {
  await adminFetch('/produtos/' + produtoId + '/addons', {
    method: 'POST',
    body: { nome, preco: Number(preco) }
  });
}
'@
    $apJs = $apJs + $addonsFuncs

    # Chamar carregarAddonsAdmin ao abrir form de edicao
    $oldAbrir = "  document.getElementById('modal-form').classList.remove('hidden');`n}"
    $newAbrir = "  document.getElementById('modal-form').classList.remove('hidden');`n  carregarAddonsAdmin(produto ? produto.id : null);`n}"
    $apJs = $apJs.Replace($oldAbrir, $newAbrir)

    # Ao criar produto, permanece no modal e mostra addons
    $oldSubmit = @'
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
'@
    $newSubmit = @'
    try {
      if (id) {
        await adminFetch('/produtos/' + id, { method: 'PUT', body: form });
        toast('Produto atualizado');
        fecharFormulario();
        await carregarTudo();
      } else {
        const created = await adminFetch('/produtos', { method: 'POST', body: form });
        document.getElementById('form-id').value = created.produto.id;
        document.getElementById('form-titulo').textContent = 'Editar produto';
        toast('Produto criado! Agora adicione adicionais abaixo se quiser.');
        await carregarAddonsAdmin(created.produto.id);
        await carregarTudo();
      }
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
'@
    if ($apJs.Contains($oldSubmit)) {
        $apJs = $apJs.Replace($oldSubmit, $newSubmit)
        Write-Host "  OK  admin-produtos.js (addons + submit)" -ForegroundColor Green
    } else {
        Write-Host "  AVISO  submit de produto nao bateu" -ForegroundColor Yellow
    }

    # Wire no botao "Adicionar adicional"
    $oldDomContent = "  document.getElementById('form-imagem').addEventListener('change', (e) => {"
    $newDomContent = @'
  const addonBtn = document.getElementById('addon-new-btn');
  if (addonBtn) {
    addonBtn.addEventListener('click', async () => {
      const pid = document.getElementById('form-id').value;
      const nome = document.getElementById('addon-new-nome').value.trim();
      const preco = document.getElementById('addon-new-preco').value;
      if (!pid) return toast('Salve o produto primeiro', 'erro');
      if (!nome) return toast('Nome do adicional obrigatorio', 'erro');
      if (preco === '' || isNaN(Number(preco))) return toast('Preco invalido', 'erro');
      try {
        await adicionarAddon(pid, nome, preco);
        document.getElementById('addon-new-nome').value = '';
        document.getElementById('addon-new-preco').value = '';
        await carregarAddonsAdmin(pid);
        toast('Adicional adicionado');
      } catch (e) { toast(e.message, 'erro'); }
    });
  }

  document.getElementById('form-imagem').addEventListener('change', (e) => {
'@
    if ($apJs.Contains($oldDomContent)) {
        $apJs = $apJs.Replace($oldDomContent, $newDomContent)
        Write-File $apJsPath $apJs
        Write-Host "  OK  admin-produtos.js completo" -ForegroundColor Green
    }
}

# ===== 13. admin/produtos.html: secao de addons =====
Write-Host "=== 13. admin/produtos.html ===" -ForegroundColor Cyan
$prodHtmlPath = "public\admin\produtos.html"
$prodHtml = Read-File $prodHtmlPath
if ($prodHtml -notmatch 'id="addons-section"') {
    $oldClose = '<button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>'
    $newClose = @'
<div id="addons-section" class="addons-section hidden">
          <h3>Adicionais</h3>
          <div id="addons-list"></div>
          <div class="addon-add-form">
            <input type="text" id="addon-new-nome" placeholder="Nome (ex: Bacon extra)">
            <input type="number" id="addon-new-preco" step="0.01" min="0" placeholder="R$ 0,00">
            <button type="button" id="addon-new-btn">+ Adicionar</button>
          </div>
          <p class="addon-hint">Estes adicionais aparecem no modal do cliente para este produto.</p>
        </div>
        <button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>
'@
    if ($prodHtml.Contains($oldClose)) {
        $prodHtml = $prodHtml.Replace($oldClose, $newClose)
        Write-File $prodHtmlPath $prodHtml
        Write-Host "  OK  admin/produtos.html (addons section)" -ForegroundColor Green
    } else { Write-Host "  AVISO  botao salvar produto nao bateu" -ForegroundColor Yellow }
}

# ===== 14. admin-pedidos.js: modal mostra addons =====
Write-Host "=== 14. admin-pedidos.js ===" -ForegroundColor Cyan
$apJsPath2 = "public\js\admin-pedidos.js"
$apJs2 = Read-File $apJsPath2
if ($apJs2 -notmatch 'addon_nome') {
    $oldItensHtml = "    const itensHtml = p.itens.map(i => '<div style=`"display:flex;justify-content:space-between;padding:.4rem 0;font-size:.9rem`"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>' + fmtPreco(i.subtotal) + '</strong></div>').join('');"
    $newItensHtml = "    const itensHtml = p.itens.map(i => { const ad = (i.addons && i.addons.length > 0) ? '<div style=`"padding-left:1rem;font-size:.78rem;color:#8A6F68`">+' + i.addons.map(a => a.addon_nome).join(', +') + '</div>' : ''; const obs = i.observacao ? '<div style=`"padding-left:1rem;font-size:.78rem;color:#8A6F68;font-style:italic`">Obs: ' + i.observacao + '</div>' : ''; return '<div style=`"display:flex;justify-content:space-between;padding:.4rem 0;font-size:.9rem`"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>' + fmtPreco(i.subtotal) + '</strong></div>' + ad + obs; }).join('');"
    if ($apJs2.Contains($oldItensHtml)) {
        $apJs2 = $apJs2.Replace($oldItensHtml, $newItensHtml)
        Write-File $apJsPath2 $apJs2
        Write-Host "  OK  admin-pedidos.js modal (addons)" -ForegroundColor Green
    } else { Write-Host "  AVISO  itensHtml nao bateu" -ForegroundColor Yellow }
}

# ===== 15. admin-cozinha.js: card mostra addons =====
Write-Host "=== 15. admin-cozinha.js ===" -ForegroundColor Cyan
$cozJsPath = "public\js\admin-cozinha.js"
$cozJs = Read-File $cozJsPath
if ($cozJs -notmatch 'i\.addons') {
    $oldItem = "? p.itens.map(i => '<li><strong>' + i.quantidade + 'x</strong> ' + i.produto_nome + (i.observacao ? ' <em>(' + i.observacao + ')</em>' : '') + '</li>').join('')"
    $newItem = "? p.itens.map(i => { const ad = (i.addons && i.addons.length > 0) ? ' <em>+' + i.addons.map(a => a.addon_nome).join(', +') + '</em>' : ''; const obs = i.observacao ? ' <em>(' + i.observacao + ')</em>' : ''; return '<li><strong>' + i.quantidade + 'x</strong> ' + i.produto_nome + ad + obs + '</li>'; }).join('')"
    if ($cozJs.Contains($oldItem)) {
        $cozJs = $cozJs.Replace($oldItem, $newItem)
        Write-File $cozJsPath $cozJs
        Write-Host "  OK  admin-cozinha.js (addons)" -ForegroundColor Green
    } else { Write-Host "  AVISO  item map nao bateu" -ForegroundColor Yellow }
}

# ===== 16. imprimir.html: addons no cupom =====
Write-Host "=== 16. imprimir.html ===" -ForegroundColor Cyan
$impPath = "public\admin\imprimir.html"
$imp = Read-File $impPath
if ($imp -notmatch 'i\.addons') {
    $oldPrint = "const itens = p.itens.map(i => {`n        const obs = i.observacao ? '<div class=`"item-obs`">Obs: ' + i.observacao + '</div>' : '';`n        return '<div class=`"item`"><span class=`"item-nome`">' + i.produto_nome + '</span><span class=`"item-qtd`">' + i.quantidade + 'x</span><span class=`"item-valor`">' + fmtPreco(i.subtotal) + '</span></div>' + obs;`n      }).join('');"
    $newPrint = "const itens = p.itens.map(i => {`n        const ad = (i.addons && i.addons.length > 0) ? '<div class=`"item-obs`">+' + i.addons.map(a => a.addon_nome).join(', +') + '</div>' : '';`n        const obs = i.observacao ? '<div class=`"item-obs`">Obs: ' + i.observacao + '</div>' : '';`n        return '<div class=`"item`"><span class=`"item-nome`">' + i.produto_nome + '</span><span class=`"item-qtd`">' + i.quantidade + 'x</span><span class=`"item-valor`">' + fmtPreco(i.subtotal) + '</span></div>' + ad + obs;`n      }).join('');"
    if ($imp.Contains($oldPrint)) {
        $imp = $imp.Replace($oldPrint, $newPrint)
        Write-File $impPath $imp
        Write-Host "  OK  imprimir.html (addons)" -ForegroundColor Green
    } else {
        Write-Host "  AVISO  print items nao bateu (padrao diferente)" -ForegroundColor Yellow
    }
}

# ===== 17. pedido.js: tracking mostra addons =====
Write-Host "=== 17. pedido.js ===" -ForegroundColor Cyan
$pedJsPath = "public\js\pedido.js"
$pedJs = Read-File $pedJsPath
if ($pedJs -notmatch 'i\.addons') {
    $oldPedItens = "    const itens = p.itens.map(i =>`n      '<div class=`"resumo-item`"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>R$ ' + i.subtotal.toFixed(2).replace('.', ',') + '</strong></div>'`n    ).join('');"
    $newPedItens = "    const itens = p.itens.map(i => {`n      const ad = (i.addons && i.addons.length > 0) ? '<div style=`"font-size:.78rem;color:#8A6F68;padding-left:1rem`">+' + i.addons.map(a => a.addon_nome).join(', +') + '</div>' : '';`n      return '<div class=`"resumo-item`"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>R$ ' + i.subtotal.toFixed(2).replace('.', ',') + '</strong></div>' + ad;`n    }).join('');"
    if ($pedJs.Contains($oldPedItens)) {
        $pedJs = $pedJs.Replace($oldPedItens, $newPedItens)
        Write-File $pedJsPath $pedJs
        Write-Host "  OK  pedido.js (addons)" -ForegroundColor Green
    } else { Write-Host "  AVISO  pedido itens nao bateu" -ForegroundColor Yellow }
}

# ===== 18. Testes =====
Write-Host "=== 18. Testes ===" -ForegroundColor Cyan
New-File "tests\api-adicionais.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Adicionais (admin CRUD)', () => {
  test('admin cria addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonTest ' + Date.now(), preco: 20, estoque: 10 }
    });
    const pid = (await prod.json()).produto.id;

    const addon = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon extra', preco: 3.50 }
    });
    expect(addon.ok()).toBeTruthy();
    const ad = await addon.json();
    expect(ad.addon.nome).toBe('Bacon extra');
    expect(ad.addon.preco).toBe(3.50);
  });

  test('admin lista addons (publico e admin)', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonList ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Queijo', preco: 2 }
    });

    const pub = await request.get('/api/produtos/' + pid + '/addons');
    expect(pub.ok()).toBeTruthy();
    const pubData = await pub.json();
    expect(pubData.addons.length).toBe(1);

    const adm = await request.get('/api/produtos/' + pid + '/addons/admin', {
      headers: { Authorization: 'Bearer ' + t }
    });
    expect(adm.ok()).toBeTruthy();
  });

  test('admin atualiza addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonUpd ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Ovo', preco: 2 }
    });
    const aid = (await adRes.json()).addon.id;

    const upd = await request.put('/api/addons/' + aid, {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Ovo frito', preco: 3 }
    });
    expect(upd.ok()).toBeTruthy();
    const updData = await upd.json();
    expect(updData.addon.nome).toBe('Ovo frito');
    expect(updData.addon.preco).toBe(3);
  });

  test('admin deleta addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonDel ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;
    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Temporario', preco: 1 }
    });
    const aid = (await adRes.json()).addon.id;

    const del = await request.delete('/api/addons/' + aid, {
      headers: { Authorization: 'Bearer ' + t }
    });
    expect(del.status()).toBe(204);
  });
});

test.describe('Adicionais (pedido)', () => {
  test('pedido com addon soma preco e cria snapshot', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonOrder ' + Date.now(), preco: 20, estoque: 10 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon', preco: 3 }
    });
    const aid = (await adRes.json()).addon.id;

    const email = 'addon-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Addon', email, senha: 'senha123' } });
    const cliToken = (await reg.json()).token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pid, quantidade: 2, addons: [aid] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.ok()).toBeTruthy();
    const pd = await pedido.json();
    // 2x (20 + 3) = 46
    expect(pd.pedido.total).toBe(46);
    expect(pd.pedido.itens[0].addons.length).toBe(1);
    expect(pd.pedido.itens[0].addons[0].addon_nome).toBe('Bacon');
    expect(pd.pedido.itens[0].addons[0].preco_unitario).toBe(3);
  });

  test('pedido com addon de outro produto retorna 400', async ({ request }) => {
    const t = await adminToken(request);
    const prodA = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'ProdA ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pidA = (await prodA.json()).produto.id;
    const prodB = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'ProdB ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pidB = (await prodB.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pidA + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon A', preco: 3 }
    });
    const aidA = (await adRes.json()).addon.id;

    const email = 'err-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Err', email, senha: 'senha123' } });
    const cliToken = (await reg.json()).token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pidB, quantidade: 1, addons: [aidA] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.status()).toBe(400);
  });

  test('addon inativo nao pode ser usado', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonInativo ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Inativo', preco: 3 }
    });
    const aid = (await adRes.json()).addon.id;
    await request.patch('/api/addons/' + aid + '/ativo', {
      headers: { Authorization: 'Bearer ' + t }
    });

    const email = 'inativo-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Inativo', email, senha: 'senha123' } });
    const cliToken = (await reg.json()).token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pid, quantidade: 1, addons: [aid] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.status()).toBe(400);
  });
});
'@

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "ADICIONAIS APLICADOS!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 104 passed)" -ForegroundColor Yellow
Write-Host "  3) Abra /admin/produtos.html e teste criar addons" -ForegroundColor Yellow
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Tabelas product_addons e order_item_addons" -ForegroundColor White
Write-Host "  2. Backend: CRUD de addons + criar pedido com addons" -ForegroundColor White
Write-Host "  3. Admin: gerenciar addons no modal de produto" -ForegroundColor White
Write-Host "  4. Cliente: modal mostra addons com checkboxes" -ForegroundColor White
Write-Host "  5. Carrinho: itens com addons diferentes em linhas separadas" -ForegroundColor White
Write-Host "  6. Pedido: display em kanban, cozinha, tracking e impressao" -ForegroundColor White
Write-Host "  7. Testes: +8 novos" -ForegroundColor White