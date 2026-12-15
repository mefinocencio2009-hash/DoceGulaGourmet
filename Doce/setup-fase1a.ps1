# setup-fase1a.ps1 - Fase 1A: settings + tempo estimado + pedido minimo
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$aa = [char]0x00E1  # a agudo
$at = [char]0x00E3  # a til
$cc = [char]0x00E7  # c cedilha
$ec = [char]0x00EA  # e circunflexo
$aaC = [char]0x00C1  # A agudo
$atC = [char]0x00C3  # A til

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# 1. Migrations: settings + delivery_zones (zones sera usado na Fase 1B)
New-File "src/config/migrations.js" @'
export function runMigrations(db) {
  const cols = db.prepare("PRAGMA table_info(users)").all().map(c => c.name);
  const tables = db.prepare("SELECT name FROM sqlite_master WHERE type='table'").all().map(t => t.name);

  if (!cols.includes('email_verificado')) {
    db.exec("ALTER TABLE users ADD COLUMN email_verificado INTEGER NOT NULL DEFAULT 1");
    console.log('Migration: coluna email_verificado adicionada');
  }
  if (!cols.includes('email_token')) {
    db.exec("ALTER TABLE users ADD COLUMN email_token TEXT");
    console.log('Migration: coluna email_token adicionada');
  }
  if (!cols.includes('reset_token')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_token TEXT");
    console.log('Migration: coluna reset_token adicionada');
  }
  if (!cols.includes('reset_expira_em')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_expira_em DATETIME");
    console.log('Migration: coluna reset_expira_em adicionada');
  }

  if (!tables.includes('settings')) {
    db.exec("CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('tempo_entrega_min', '40')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('tempo_retirada_min', '15')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('pedido_minimo', '0')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('taxa_entrega_fixa', '5')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('whatsapp_loja', '5511999999999')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('nome_loja', 'Doce Gula')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('endereco_loja', 'Rua Exemplo, 123 - Centro, Sao Paulo - SP')");
    console.log('Migration: tabela settings criada com defaults');
  }

  if (!tables.includes('delivery_zones')) {
    db.exec("CREATE TABLE delivery_zones (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "bairro TEXT NOT NULL UNIQUE, " +
      "taxa REAL NOT NULL CHECK(taxa >= 0), " +
      "tempo_extra_min INTEGER NOT NULL DEFAULT 0, " +
      "ativo INTEGER NOT NULL DEFAULT 1)");
    console.log('Migration: tabela delivery_zones criada');
  }
}
'@

# 2. settingsController
New-File "src/controllers/settingsController.js" @'
import db from '../config/db.js';

const PUBLICAS = ['tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'whatsapp_loja', 'nome_loja', 'endereco_loja'];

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
'@

# 3. routes/config.js
New-File "src/routes/config.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { publicas, todas, atualizar } from '../controllers/settingsController.js';

const router = Router();
router.get('/publica', publicas);
router.get('/', autenticar, autorizarAdmin, todas);
router.put('/', autenticar, autorizarAdmin, atualizar);

export default router;
'@

# 4. orderController: usar settings + validar pedido minimo
New-File "src/controllers/orderController.js" @'
import db from '../config/db.js';
import { validarCupomDb } from './couponController.js';
import { verificarFidelidade } from './loyaltyController.js';

const STATUS_VALIDOS = ['PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO'];
const FORMAS_PGTO = ['pix','dinheiro','cartao_entrega'];
const TIPOS_ENTREGA = ['entrega','retirada'];

function getSettings() {
  const rows = db.prepare('SELECT key, value FROM settings').all();
  const out = {};
  for (const r of rows) out[r.key] = r.value;
  return out;
}

const criarPedidoTx = db.transaction((cliente_id, payload) => {
  const cfg = getSettings();
  const { itens, tipo_entrega, forma_pagamento, endereco, observacao, cupom_codigo } = payload;
  if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  if (!FORMAS_PGTO.includes(forma_pagamento)) throw { status: 400, message: 'Forma de pagamento invalida' };
  if (!TIPOS_ENTREGA.includes(tipo_entrega)) throw { status: 400, message: 'Tipo de entrega invalido' };
  if (tipo_entrega === 'entrega') {
    if (!endereco || !endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
      throw { status: 400, message: 'Endereco completo e obrigatorio para entrega' };
    }
  }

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

  const pedido_minimo = Number(cfg.pedido_minimo || 0);
  if (pedido_minimo > 0 && subtotal < pedido_minimo) {
    throw { status: 400, message: 'Pedido minimo e R$ ' + pedido_minimo.toFixed(2).replace('.', ',') + '. Adicione mais itens.' };
  }

  let desconto = 0;
  let cupomAplicado = null;
  if (cupom_codigo) {
    const r = validarCupomDb(cupom_codigo, subtotal);
    if (!r.ok) throw { status: 400, message: r.erro };
    desconto = r.desconto;
    cupomAplicado = r.cupom;
  }

  let taxa = 0;
  if (tipo_entrega === 'entrega') {
    const taxa_fixa = Number(cfg.taxa_entrega_fixa || 5);
    if (endereco && endereco.bairro) {
      const zona = db.prepare("SELECT taxa FROM delivery_zones WHERE bairro = ? COLLATE NOCASE AND ativo = 1").get(endereco.bairro.trim());
      taxa = zona ? zona.taxa : taxa_fixa;
    } else {
      taxa = taxa_fixa;
    }
  }

  const total = Math.max(0, subtotal + taxa - desconto);

  const info = db.prepare(
    'INSERT INTO orders (cliente_id, status, total, taxa_entrega, desconto, forma_pagamento, tipo_entrega, ' +
    'endereco_rua, endereco_numero, endereco_bairro, endereco_cidade, endereco_cep, endereco_complemento, observacao) ' +
    "VALUES (?, 'PENDENTE', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).run(cliente_id, total, taxa, desconto, forma_pagamento, tipo_entrega, endereco?.rua || null, endereco?.numero || null, endereco?.bairro || null, endereco?.cidade || null, endereco?.cep || null, endereco?.complemento || null, observacao || null);

  const pedido_id = info.lastInsertRowid;
  const stmtItem = db.prepare('INSERT INTO order_items (pedido_id, produto_id, produto_nome, preco_unitario, quantidade, subtotal, observacao) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const stmtEstoque = db.prepare('UPDATE products SET estoque = estoque - ? WHERE id = ?');
  for (const it of processados) {
    stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
  if (cupomAplicado) db.prepare('UPDATE coupons SET usos_atuais = usos_atuais + 1 WHERE id = ?').run(cupomAplicado.id);
  return pedido_id;
});

function buscarCompleto(id) {
  const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
  if (!pedido) return null;
  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  const cliente = db.prepare('SELECT nome, email, telefone FROM users WHERE id = ?').get(pedido.cliente_id);
  return Object.assign({}, pedido, { itens, cliente });
}

export function criar(req, res, next) {
  try { res.status(201).json({ pedido: buscarCompleto(criarPedidoTx(req.user.id, req.body || {})) }); }
  catch (err) { if (err.status) return res.status(err.status).json({ erro: err.message }); next(err); }
}

export function listarMeus(req, res) {
  res.json({ pedidos: db.prepare('SELECT * FROM orders WHERE cliente_id = ? ORDER BY criado_em DESC').all(req.user.id) });
}

export function buscarPorId(req, res) {
  const pedido = buscarCompleto(req.params.id);
  if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
  if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
  res.json({ pedido });
}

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
  res.json({ pedidos, total, pagina, por_pagina: porPagina, total_paginas: Math.max(1, Math.ceil(total / porPagina)) });
}

export function atualizarStatus(req, res, next) {
  try {
    const { id } = req.params;
    const { status } = req.body || {};
    if (!STATUS_VALIDOS.includes(status)) return res.status(400).json({ erro: 'Status invalido' });
    const pedido = db.prepare('SELECT id, cliente_id FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);
    let cupons_fidelidade = [];
    if (status === 'ENTREGUE') cupons_fidelidade = verificarFidelidade(pedido.cliente_id);
    res.json({ id: Number(id), status, cupons_fidelidade });
  } catch (err) { next(err); }
}

export function cancelar(req, res, next) {
  try {
    const { id } = req.params;
    const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
    if (['ENTREGUE','CANCELADO','SAIU_ENTREGA'].includes(pedido.status)) return res.status(400).json({ erro: 'Pedido nao pode ser cancelado neste status' });
    const tx = db.transaction(() => {
      const itens = db.prepare('SELECT produto_id, quantidade FROM order_items WHERE pedido_id = ?').all(id);
      const stmt = db.prepare('UPDATE products SET estoque = estoque + ? WHERE id = ? AND ativo = 1');
      for (const it of itens) if (it.produto_id) stmt.run(it.quantidade, it.produto_id);
      db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run('CANCELADO', id);
    });
    tx();
    res.json({ id: Number(id), status: 'CANCELADO' });
  } catch (err) { next(err); }
}
'@

# 5. server.js: montar rota /api/config
$serverPath = "src\server.js"
$sc = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $serverPath), [System.Text.Encoding]::UTF8)
if (-not $sc.Contains("configRoutes")) {
    $sc = $sc.Replace("import loyaltyRoutes from './routes/loyalty.js';",
        "import loyaltyRoutes from './routes/loyalty.js';`nimport configRoutes from './routes/config.js';")
    $sc = $sc.Replace("app.use('/api/fidelidade', loyaltyRoutes);",
        "app.use('/api/fidelidade', loyaltyRoutes);`napp.use('/api/config', configRoutes);")
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $serverPath), $sc, $utf8)
    Write-Host "OK  src/server.js (rota /api/config)" -ForegroundColor Green
}

# 6. api.js: helper getConfig
$apiJsPath = "public\js\api.js"
$aj = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $apiJsPath), [System.Text.Encoding]::UTF8)
if (-not $aj.Contains('getConfig')) {
    $aj = $aj + @'

// Helper global: config publica (tempo estimado, pedido minimo, etc)
let _configCache = null;
async function getConfig() {
  if (_configCache) return _configCache;
  try {
    _configCache = await apiFetch('/config/publica');
    return _configCache;
  } catch { return {}; }
}
'@
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $apiJsPath), $aj, $utf8)
    Write-Host "OK  public/js/api.js (getConfig)" -ForegroundColor Green
}

# 7. Admin: link na sidebar
$acPath = "public\js\admin-common.js"
$ac = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $acPath), [System.Text.Encoding]::UTF8)
if (-not $ac.Contains("configuracoes.html")) {
    $oldLinks = "    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' },"
    $newLinks = "    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' },`n    { href: '/admin/configuracoes.html', label: 'Configuracoes', icon: 'G', key: 'config' },"
    if ($ac.Contains($oldLinks)) {
        $ac = $ac.Replace($oldLinks, $newLinks)
        [System.IO.File]::WriteAllText((Join-Path (Get-Location) $acPath), $ac, $utf8)
        Write-Host "OK  public/js/admin-common.js (link Configuracoes)" -ForegroundColor Green
    }
}

# 8. Admin pagina de configuracoes
New-File "public/admin/configuracoes.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Configuracoes - Doce Gula Admin</title>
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
        <div><h1>Configuracoes</h1><p class="subtitulo">Ajustes gerais da loja</p></div>
      </div>

      <div style="max-width:640px">
        <div class="chart-card">
          <h2>Loja</h2>
          <form class="form-admin" id="form-config">
            <label>Nome da loja <input type="text" id="nome_loja" required></label>
            <label>Endereco da loja <input type="text" id="endereco_loja"></label>
            <label>WhatsApp da loja (so numeros, com 55) <input type="text" id="whatsapp_loja" placeholder="5511999999999"></label>
            <hr style="border:none;border-top:1px solid var(--borda);margin:1rem 0">
            <h3 style="font-size:1rem;margin-bottom:.5rem">Tempos estimados</h3>
            <div class="row">
              <label>Tempo de entrega (min) <input type="number" id="tempo_entrega_min" min="5" max="180"></label>
              <label>Tempo de retirada (min) <input type="number" id="tempo_retirada_min" min="5" max="120"></label>
            </div>
            <hr style="border:none;border-top:1px solid var(--borda);margin:1rem 0">
            <h3 style="font-size:1rem;margin-bottom:.5rem">Regras de pedido</h3>
            <div class="row">
              <label>Pedido minimo (R$) <input type="number" id="pedido_minimo" step="0.01" min="0"></label>
              <label>Taxa de entrega fixa (R$) <input type="number" id="taxa_entrega_fixa" step="0.01" min="0"></label>
            </div>
            <p style="font-size:.8rem;color:#6E6E73;margin-top:.5rem">Pedido minimo: deixe 0 para nao ter minimo. Taxa fixa: usada quando o bairro nao tem taxa especifica em "Entregas".</p>
            <button type="submit" class="btn-admin btn-admin-primary btn-block" style="margin-top:1rem">Salvar configuracoes</button>
          </form>
        </div>
      </div>
    </main>
  </div>

  <div id="toast" class="toast hidden"></div>
  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-configuracoes.js"></script>
</body>
</html>
'@

New-File "public/js/admin-configuracoes.js" @'
document.addEventListener('DOMContentLoaded', async () => {
  if (!guardAdmin()) return;
  renderSidebar('config');

  try {
    const data = await adminFetch('/config');
    const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa'];
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el && data[k] !== undefined) el.value = data[k];
    }
  } catch (err) { toast(err.message, 'erro'); }

  document.getElementById('form-config').addEventListener('submit', async (e) => {
    e.preventDefault();
    const body = {};
    const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa'];
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el) body[k] = el.value;
    }
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      await adminFetch('/config', { method: 'PUT', body });
      toast('Configuracoes salvas');
      setLoading(btn, false);
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });
});
'@

# 9. index.html: badge de tempo no hero
$idxPath = "public\index.html"
$idx = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $idxPath), [System.Text.Encoding]::UTF8)
if (-not $idx.Contains('tempo-info')) {
    $idx = $idx.Replace(
        '<a href="#cardapio" class="btn btn-primario">Ver cardapio</a>',
        '<a href="#cardapio" class="btn btn-primario">Ver cardapio</a>
      <p id="tempo-info" class="tempo-info hidden" style="margin-top:1.25rem;color:var(--texto-secundario);font-size:.9rem;font-weight:600"></p>'
    )
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $idxPath), $idx, $utf8)
    Write-Host "OK  public/index.html (badge tempo)" -ForegroundColor Green
}

# 10. app.js: mostrar tempo ao carregar
$appJsPath = "public\js\app.js"
$appj = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $appJsPath), [System.Text.Encoding]::UTF8)
if (-not $appj.Contains('mostrarTempoInfo')) {
    $appj = $appj.Replace(
        'document.addEventListener(''DOMContentLoaded'', () => {',
        'document.addEventListener(''DOMContentLoaded'', async () => {'
    )
    $appj = $appj.Replace(
        'configurarHeader();',
        'mostrarTempoInfo();
  configurarHeader();'
    )
    $appj = $appj + @'

async function mostrarTempoInfo() {
  try {
    const cfg = await getConfig();
    const el = document.getElementById('tempo-info');
    if (!el) return;
    const partes = [];
    if (cfg.tempo_entrega_min) partes.push('Entrega em ~' + cfg.tempo_entrega_min + ' min');
    if (cfg.tempo_retirada_min) partes.push('Retirada em ~' + cfg.tempo_retirada_min + ' min');
    if (partes.length > 0) {
      el.textContent = partes.join(' - ');
      el.classList.remove('hidden');
    }
  } catch {}
}
'@
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $appJsPath), $appj, $utf8)
    Write-Host "OK  public/js/app.js (mostrarTempoInfo)" -ForegroundColor Green
}

# 11. checkout.html: aviso de pedido minimo + tempo
$coPath = "public\checkout.html"
$co = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $coPath), [System.Text.Encoding]::UTF8)
if (-not $co.Contains('aviso-minimo')) {
    $co = $co.Replace(
        '<button id="btn-confirmar" class="btn btn-primario btn-block">Confirmar pedido</button>',
        '<div id="aviso-minimo" class="hidden" style="background:#FFF2D9;border-left:4px solid #E8A93F;padding:.75rem 1rem;border-radius:10px;margin-bottom:1rem;font-size:.9rem;color:#B37B00;font-weight:600"></div>
          <button id="btn-confirmar" class="btn btn-primario btn-block">Confirmar pedido</button>'
    )
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $coPath), $co, $utf8)
    Write-Host "OK  public/checkout.html (aviso minimo)" -ForegroundColor Green
}

# 12. checkout.js: validar pedido minimo + tempo
$coJsPath = "public\js\checkout.js"
$coj = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $coJsPath), [System.Text.Encoding]::UTF8)
if (-not $coj.Contains('cfgCheckout')) {
    $coj = $coj -replace 'let cupomAplicado = null;', "let cupomAplicado = null;`nlet cfgCheckout = { pedido_minimo: 0, taxa_entrega_fixa: 5, tempo_entrega_min: 40, tempo_retirada_min: 15 };"
    $coj = $coj -replace 'function renderizarResumo\(\) \{', @'
function renderizarResumo() {
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }
  const subtotal = carrinho.total();
  const minimo = Number(cfgCheckout.pedido_minimo || 0);
  const aviso = document.getElementById('aviso-minimo');
  const btnConf = document.getElementById('btn-confirmar');
  if (minimo > 0 && subtotal < minimo) {
    if (aviso) {
      aviso.textContent = 'Pedido minimo e R$ ' + minimo.toFixed(2).replace('.', ',') + '. Faltam R$ ' + (minimo - subtotal).toFixed(2).replace('.', ',') + '.';
      aviso.classList.remove('hidden');
    }
    if (btnConf) btnConf.disabled = true;
  } else {
    if (aviso) aviso.classList.add('hidden');
    if (btnConf) btnConf.disabled = false;
  }
'@
    $coj = $coj -replace "const TAXA_ENTREGA = 5\.00;", "const TAXA_ENTREGA = 5.00; // fallback"
    $coj = $coj -replace 'document\.addEventListener\(''DOMContentLoaded'', \(\) => \{', @'
document.addEventListener('DOMContentLoaded', async () => {
  try { cfgCheckout = Object.assign(cfgCheckout, await getConfig()); } catch {}
'@
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $coJsPath), $coj, $utf8)
    Write-Host "OK  public/js/checkout.js (minimo + cfg)" -ForegroundColor Green
}

# 13. Modal login: garantir link "Sou administrador"
$idx = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $idxPath), [System.Text.Encoding]::UTF8)
if (-not $idx.Contains('Sou administrador')) {
    $oldToggle = 'Nao tem conta? Cadastre-se</a></p>'
    if ($idx.Contains($oldToggle)) {
        $idx = $idx.Replace($oldToggle,
            'Nao tem conta? Cadastre-se</a></p><p class="login-toggle" style="margin-top:.75rem;padding-top:.75rem;border-top:1px solid var(--borda);font-size:.8rem"><a href="/admin/login.html" style="color:var(--texto-secundario)">Sou administrador</a></p>')
        [System.IO.File]::WriteAllText((Join-Path (Get-Location) $idxPath), $idx, $utf8)
        Write-Host "OK  public/index.html (link Sou administrador)" -ForegroundColor Green
    }
}

# 14. Testes
New-File "tests/api-fase1a.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Configuracoes da loja', () => {
  let token = null;
  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('GET /api/config/publica retorna defaults', async ({ request }) => {
    const r = await request.get('/api/config/publica');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.tempo_entrega_min).toBeTruthy();
    expect(data.tempo_retirada_min).toBeTruthy();
    expect(data.pedido_minimo).toBeDefined();
    expect(data.taxa_entrega_fixa).toBeDefined();
  });

  test('GET /api/config sem auth retorna 401', async ({ request }) => {
    const r = await request.get('/api/config');
    expect(r.status()).toBe(401);
  });

  test('GET /api/config com admin retorna todas', async ({ request }) => {
    const r = await request.get('/api/config', { headers: { Authorization: 'Bearer ' + token } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.tempo_entrega_min).toBeTruthy();
  });

  test('PUT /api/config atualiza valores', async ({ request }) => {
    const antes = await (await request.get('/api/config', { headers: { Authorization: 'Bearer ' + token } })).json();
    const r = await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { tempo_entrega_min: '55' }
    });
    expect(r.ok()).toBeTruthy();
    const dep = await (await request.get('/api/config/publica')).json();
    expect(dep.tempo_entrega_min).toBe('55');
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { tempo_entrega_min: antes.tempo_entrega_min }
    });
  });
});

test.describe('Pedido minimo', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    // cria produto barato
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'Produto Min ' + Date.now(), preco: 5, estoque: 10 }
    });
    prodId = (await prod.json()).produto.id;
    // cria cliente
    const email = 'min-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Min', email, senha: 'senha123' } });
    clienteT = (await reg.json()).token;
  });

  test('pedido abaixo do minimo e bloqueado', async ({ request }) => {
    // ativa pedido_minimo = 20
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '20' }
    });
    // tenta criar pedido de R$5 (1 unidade do produto)
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens: [{ produto_id: prodId, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(400);
    const data = await r.json();
    expect(data.erro).toContain('minimo');
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '0' }
    });
  });

  test('pedido acima do minimo passa', async ({ request }) => {
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '20' }
    });
    // 5 unidades x R$5 = R$25
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens: [{ produto_id: prodId, quantidade: 5 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.ok()).toBeTruthy();
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '0' }
    });
  });
});
'@

# 15. Aplicar acentos faltando (pos-write, em arquivos especificos)
$filesParaAcentuar = @(
  'public\admin\configuracoes.html',
  'public\js\admin-configuracoes.js',
  'public\js\admin-common.js',
  'public\index.html',
  'public\js\app.js',
  'public\checkout.html',
  'public\js\checkout.js'
)
foreach ($f in $filesParaAcentuar) {
  $full = Join-Path (Get-Location) $f
  if (-not (Test-Path $full)) { continue }
  $c = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
  $c = $c -replace '\bConfiguracoes\b', "Configura${cc}${ot}es"
  $c = $c -replace '\bconfiguracoes\b', "configura${cc}${ot}es"
  $c = $c -replace '\bConfiguracao\b', "Configura${cc}${at}o"
  $c = $c -replace '\bconfiguracao\b', "configura${cc}${at}o"
  $c = $c -replace '\bEndereco\b', "Endere${cc}o"
  $c = $c -replace '\bendereco\b', "endere${cc}o"
  $c = $c -replace '\bCardapio\b', "Card${aa}pio"
  $c = $c -replace '\bcardapio\b', "card${aa}pio"
  $c = $c -replace '\bNao\b', "N${at}o"
  $c = $c -replace '\bnao\b', "n${at}o"
  $c = $c -replace '\bMinimo\b', "M${aa}nimo"
  $c = $c -replace '\bminimo\b', "m${aa}nimo"
  $c = $c -replace '\bminimos\b', "m${aa}nimos"
  $c = $c -replace '\bTempo\b', "Tempo"
  $c = $c -replace '\bSo\b', "S${o}"
  $c = $c -replace '\bSao\b', "S${at}o"
  $c = $c -replace '\bPaulo\b', "Paulo"
  $c = $c -replace '\bhorario\b', "hor${aa}rio"
  $c = $c -replace '\bHorario\b', "Hor${aa}rio"
  [System.IO.File]::WriteAllText($full, $c, $utf8)
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "FASE 1A aplicada!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Tabela settings + delivery_zones (base para 1B)" -ForegroundColor White
Write-Host "  2. API /api/config (publica e admin)" -ForegroundColor White
Write-Host "  3. Pagina /admin/configuracoes.html" -ForegroundColor White
Write-Host "  4. Link 'Configuracoes' na sidebar do admin" -ForegroundColor White
Write-Host "  5. Tempo estimado no hero (cliente)" -ForegroundColor White
Write-Host "  6. Pedido minimo no checkout (aviso + validacao)" -ForegroundColor White
Write-Host "  7. Link 'Sou administrador' no modal de login" -ForegroundColor White
Write-Host "  8. Testes: +6 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 57 passed)" -ForegroundColor Yellow
Write-Host "  3) Abra /admin/configuracoes.html e ajuste os valores" -ForegroundColor Yellow