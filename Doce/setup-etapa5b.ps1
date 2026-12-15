# setup-etapa5b.ps1 - Etapa 5B: paginas do admin
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# Atualiza listarTodos para incluir nome do cliente (usado no Kanban)
New-File "src/controllers/orderController.js" @'
import db from '../config/db.js';

const TAXA_ENTREGA = Number(process.env.TAXA_ENTREGA || 5);
const STATUS_VALIDOS = ['PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO'];
const FORMAS_PGTO = ['pix','dinheiro','cartao_entrega'];
const TIPOS_ENTREGA = ['entrega','retirada'];

const criarPedidoTx = db.transaction((cliente_id, payload) => {
  const { itens, tipo_entrega, forma_pagamento, endereco, observacao } = payload;

  if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  if (!FORMAS_PGTO.includes(forma_pagamento)) throw { status: 400, message: 'Forma de pagamento invalida' };
  if (!TIPOS_ENTREGA.includes(tipo_entrega)) throw { status: 400, message: 'Tipo de entrega invalido' };
  if (tipo_entrega === 'entrega') {
    if (!endereco || !endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
      throw { status: 400, message: 'Endereco completo e obrigatorio para entrega' };
    }
  }

  let total = 0;
  const processados = [];
  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) throw { status: 400, message: 'Quantidade invalida' };
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };
    const subtotal = produto.preco * qtd;
    total += subtotal;
    processados.push({ produto_id: produto.id, produto_nome: produto.nome, preco_unitario: produto.preco, quantidade: qtd, subtotal, observacao: item.observacao || null });
  }
  const taxa = tipo_entrega === 'entrega' ? TAXA_ENTREGA : 0;
  total += taxa;

  const info = db.prepare(
    'INSERT INTO orders (cliente_id, status, total, taxa_entrega, desconto, forma_pagamento, tipo_entrega, ' +
    'endereco_rua, endereco_numero, endereco_bairro, endereco_cidade, endereco_cep, endereco_complemento, observacao) ' +
    "VALUES (?, 'PENDENTE', ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).run(cliente_id, total, taxa, forma_pagamento, tipo_entrega, endereco?.rua || null, endereco?.numero || null, endereco?.bairro || null, endereco?.cidade || null, endereco?.cep || null, endereco?.complemento || null, observacao || null);

  const pedido_id = info.lastInsertRowid;
  const stmtItem = db.prepare('INSERT INTO order_items (pedido_id, produto_id, produto_nome, preco_unitario, quantidade, subtotal, observacao) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const stmtEstoque = db.prepare('UPDATE products SET estoque = estoque - ? WHERE id = ?');
  for (const it of processados) {
    stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
  return pedido_id;
});

function buscarCompleto(id) {
  const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
  if (!pedido) return null;
  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  const cliente = db.prepare('SELECT nome, email FROM users WHERE id = ?').get(pedido.cliente_id);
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
  const { status } = req.query;
  let sql = 'SELECT o.*, u.nome AS cliente_nome FROM orders o LEFT JOIN users u ON u.id = o.cliente_id';
  const params = [];
  if (status) { sql += ' WHERE o.status = ?'; params.push(status); }
  sql += ' ORDER BY o.criado_em DESC LIMIT 200';
  res.json({ pedidos: db.prepare(sql).all(...params) });
}

export function atualizarStatus(req, res, next) {
  try {
    const { id } = req.params;
    const { status } = req.body || {};
    if (!STATUS_VALIDOS.includes(status)) return res.status(400).json({ erro: 'Status invalido' });
    if (!db.prepare('SELECT id FROM orders WHERE id = ?').get(id)) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);
    res.json({ id: Number(id), status });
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

# ----- DASHBOARD -----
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
        <button class="btn-admin btn-admin-sec" onclick="location.reload()">Atualizar</button>
      </div>

      <div class="kpi-grid">
        <div class="kpi-card"><div class="kpi-label">Pedidos hoje</div><div class="kpi-valor" id="kpi-pedidos">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Faturamento hoje</div><div class="kpi-valor destaque" id="kpi-faturamento">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Ticket medio</div><div class="kpi-valor" id="kpi-ticket">-</div></div>
        <div class="kpi-card"><div class="kpi-label">Em andamento</div><div class="kpi-valor" id="kpi-andamento">-</div></div>
      </div>

      <div class="chart-card">
        <h2>Faturamento dos ultimos 7 dias</h2>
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

New-File "public/js/admin-dashboard.js" @'
document.addEventListener('DOMContentLoaded', async () => {
  if (!guardAdmin()) return;
  renderSidebar('dashboard');

  try {
    const [kpis, vendas, top, cats] = await Promise.all([
      adminFetch('/admin/stats/kpis'),
      adminFetch('/admin/stats/vendas-por-dia?dias=7'),
      adminFetch('/admin/stats/top-produtos?limit=5'),
      adminFetch('/admin/stats/por-categoria')
    ]);

    document.getElementById('kpi-pedidos').textContent = kpis.pedidos_hoje;
    document.getElementById('kpi-faturamento').textContent = fmtPreco(kpis.faturamento_hoje);
    document.getElementById('kpi-ticket').textContent = fmtPreco(kpis.ticket_medio);
    document.getElementById('kpi-andamento').textContent = kpis.em_andamento;

    const labelsDias = vendas.dias.map(d => {
      const [, m, day] = d.dia.split('-');
      return day + '/' + m;
    });
    new Chart(document.getElementById('chart-vendas'), {
      type: 'line',
      data: {
        labels: labelsDias.length ? labelsDias : ['Sem dados'],
        datasets: [{
          label: 'Faturamento (R$)',
          data: vendas.dias.length ? vendas.dias.map(d => d.faturamento) : [0],
          borderColor: '#C9184A',
          backgroundColor: 'rgba(201,24,74,0.12)',
          fill: true,
          tension: 0.3,
          borderWidth: 3,
          pointBackgroundColor: '#C9184A',
          pointRadius: 5
        }]
      },
      options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
    });

    new Chart(document.getElementById('chart-top'), {
      type: 'bar',
      data: {
        labels: top.produtos.length ? top.produtos.map(p => p.nome.length > 20 ? p.nome.slice(0,20) + '...' : p.nome) : ['Sem dados'],
        datasets: [{
          label: 'Quantidade vendida',
          data: top.produtos.length ? top.produtos.map(p => p.quantidade) : [0],
          backgroundColor: '#E8892F',
          borderRadius: 8
        }]
      },
      options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
    });

    new Chart(document.getElementById('chart-categorias'), {
      type: 'doughnut',
      data: {
        labels: cats.categorias.length ? cats.categorias.map(c => c.categoria) : ['Sem dados'],
        datasets: [{
          data: cats.categorias.length ? cats.categorias.map(c => c.total) : [1],
          backgroundColor: ['#C9184A', '#E8892F', '#FFC43D', '#8B0F33', '#2FA36B', '#6E6E73']
        }]
      },
      options: { responsive: true, maintainAspectRatio: false }
    });
  } catch (err) { toast(err.message, 'erro'); }
});
'@

# ----- PEDIDOS -----
New-File "public/admin/pedidos.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Pedidos - Doce Gula Admin</title>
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
          <h1>Pedidos</h1>
          <p class="subtitulo">Arraste os cards para mudar o status</p>
        </div>
        <div style="display:flex;gap:.5rem">
          <button class="btn-admin btn-admin-sec" id="btn-som">Som: OFF</button>
          <button class="btn-admin btn-admin-sec" onclick="location.reload()">Atualizar</button>
        </div>
      </div>

      <div class="kanban" id="kanban"></div>
    </main>
  </div>

  <div id="modal-pedido" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharModal()">X</button>
      <h2 id="modal-titulo">Pedido</h2>
      <div id="modal-conteudo"></div>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-pedidos.js"></script>
</body>
</html>
'@

New-File "public/js/admin-pedidos.js" @'
const COLUNAS = [
  { key: 'PENDENTE', label: 'Novo' },
  { key: 'CONFIRMADO', label: 'Confirmado' },
  { key: 'EM_PREPARO', label: 'Em preparo' },
  { key: 'PRONTO', label: 'Pronto' },
  { key: 'SAIU_ENTREGA', label: 'Saiu entrega' },
  { key: 'ENTREGUE', label: 'Entregue' }
];

let pedidosCache = [];
let audioCtx = null;
let arrastando = false;
let contagemAnteriorPendentes = null;

function tempoDesde(data) {
  const diff = Math.floor((Date.now() - new Date(data).getTime()) / 1000);
  if (diff < 60) return diff + 's';
  if (diff < 3600) return Math.floor(diff / 60) + 'min';
  return Math.floor(diff / 3600) + 'h ' + Math.floor((diff % 3600) / 60) + 'min';
}

function classeTempo(data, status) {
  if (status === 'ENTREGUE' || status === 'CANCELADO') return '';
  const min = (Date.now() - new Date(data).getTime()) / 60000;
  if (min > 15) return 'velho';
  if (min > 8) return 'medio';
  return '';
}

function tocarSom() {
  if (!audioCtx) return;
  const osc = audioCtx.createOscillator();
  const gain = audioCtx.createGain();
  osc.connect(gain); gain.connect(audioCtx.destination);
  osc.frequency.value = 880; osc.type = 'sine';
  gain.gain.setValueAtTime(0.3, audioCtx.currentTime);
  gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + 0.6);
  osc.start(); osc.stop(audioCtx.currentTime + 0.6);
}

async function carregarPedidos(silencioso) {
  try {
    const data = await adminFetch('/pedidos');
    const novos = data.pedidos;
    const pendentes = novos.filter(p => p.status === 'PENDENTE').length;

    if (!silencioso && contagemAnteriorPendentes !== null && pendentes > contagemAnteriorPendentes) {
      tocarSom();
      toast('Novo pedido chegou!', 'aviso');
    }
    contagemAnteriorPendentes = pendentes;
    pedidosCache = novos;
    renderKanban();
  } catch (err) {
    if (!silencioso) toast(err.message, 'erro');
  }
}

function renderKanban() {
  const kanban = document.getElementById('kanban');
  kanban.innerHTML = COLUNAS.map(col => {
    const items = pedidosCache.filter(p => p.status === col.key);
    return '<div class="kanban-col" data-status="' + col.key + '">' +
      '<div class="kanban-col-header">' + col.label + '<span class="kanban-col-count">' + items.length + '</span></div>' +
      '<div class="kanban-col-body" data-status="' + col.key + '">' +
      (items.length === 0 ? '<p style="text-align:center;color:#999;font-size:.8rem;padding:1rem">Vazio</p>' :
        items.map(p => renderCard(p)).join('')) +
      '</div></div>';
  }).join('');

  kanban.querySelectorAll('.kanban-card').forEach(card => {
    card.addEventListener('dragstart', (e) => {
      arrastando = true;
      card.classList.add('arrastando');
      e.dataTransfer.setData('text/plain', card.dataset.id);
      e.dataTransfer.effectAllowed = 'move';
    });
    card.addEventListener('dragend', () => {
      arrastando = false;
      card.classList.remove('arrastando');
    });
    card.addEventListener('click', () => abrirModal(Number(card.dataset.id)));
  });

  kanban.querySelectorAll('.kanban-col-body').forEach(col => {
    col.addEventListener('dragover', (e) => { e.preventDefault(); col.classList.add('drag-over'); });
    col.addEventListener('dragleave', () => col.classList.remove('drag-over'));
    col.addEventListener('drop', async (e) => {
      e.preventDefault();
      col.classList.remove('drag-over');
      const id = Number(e.dataTransfer.getData('text/plain'));
      const novoStatus = col.dataset.status;
      const pedido = pedidosCache.find(p => p.id === id);
      if (!pedido || pedido.status === novoStatus) return;
      try {
        await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: novoStatus } });
        toast('Pedido #' + id + ' movido para ' + novoStatus);
        await carregarPedidos(true);
      } catch (err) { toast(err.message, 'erro'); }
    });
  });
}

function renderCard(p) {
  const cls = classeTempo(p.criado_em, p.status);
  return '<div class="kanban-card" draggable="true" data-id="' + p.id + '">' +
    '<div class="kanban-card-top"><span class="kanban-card-id">#' + p.id + '</span><span class="kanban-card-tempo ' + cls + '">' + tempoDesde(p.criado_em) + '</span></div>' +
    '<div class="kanban-card-cliente">' + (p.cliente_nome || 'Cliente') + '</div>' +
    '<div class="kanban-card-valor">' + fmtPreco(p.total) + '</div>' +
    '<div class="kanban-card-itens">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + ' · ' + p.forma_pagamento + '</div>' +
    '</div>';
}

async function abrirModal(id) {
  try {
    const data = await adminFetch('/pedidos/' + id);
    const p = data.pedido;
    document.getElementById('modal-titulo').textContent = 'Pedido #' + p.id;
    const itensHtml = p.itens.map(i => '<div style="display:flex;justify-content:space-between;padding:.4rem 0;font-size:.9rem"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>' + fmtPreco(i.subtotal) + '</strong></div>').join('');
    const endereco = p.tipo_entrega === 'entrega' ?
      '<p style="margin:.5rem 0"><strong>Endereco:</strong><br>' + (p.endereco_rua || '') + ', ' + (p.endereco_numero || '') + (p.endereco_complemento ? ' - ' + p.endereco_complemento : '') + '<br>' + (p.endereco_bairro || '') + ' - ' + (p.endereco_cidade || '') + '<br>CEP: ' + (p.endereco_cep || '') + '</p>' :
      '<p style="margin:.5rem 0"><strong>Retirada na loja</strong></p>';

    document.getElementById('modal-conteudo').innerHTML =
      '<p style="margin-bottom:1rem;color:#666"><strong>' + (p.cliente ? p.cliente.nome : 'Cliente') + '</strong> · ' + fmtData(p.criado_em) + '</p>' +
      '<p><strong>Status:</strong> ' + p.status + '</p>' +
      '<p><strong>Pagamento:</strong> ' + p.forma_pagamento + '</p>' +
      endereco +
      (p.observacao ? '<p style="margin:.5rem 0"><strong>Obs:</strong> ' + p.observacao + '</p>' : '') +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      itensHtml +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      '<div style="display:flex;justify-content:space-between;font-size:1.1rem"><strong>Total</strong><strong style="color:#C9184A">' + fmtPreco(p.total) + '</strong></div>' +
      '<div style="display:flex;gap:.5rem;margin-top:1.5rem;flex-wrap:wrap">' +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' ? '<button class="btn-admin btn-admin-primary" onclick="avancarStatus(' + p.id + ',\'' + p.status + '\')">Avancar status</button>' : '') +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' && p.status !== 'SAIU_ENTREGA' ? '<button class="btn-admin btn-admin-danger" onclick="cancelarPedido(' + p.id + ')">Cancelar</button>' : '') +
      '</div>';
    document.getElementById('modal-pedido').classList.remove('hidden');
  } catch (err) { toast(err.message, 'erro'); }
}

const PROXIMO = { PENDENTE: 'CONFIRMADO', CONFIRMADO: 'EM_PREPARO', EM_PREPARO: 'PRONTO', PRONTO: 'SAIU_ENTREGA', SAIU_ENTREGA: 'ENTREGUE' };

async function avancarStatus(id, statusAtual) {
  const proximo = PROXIMO[statusAtual];
  if (!proximo) return;
  try {
    await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    toast('Pedido #' + id + ' avancado para ' + proximo);
    fecharModal();
    await carregarPedidos(true);
  } catch (err) { toast(err.message, 'erro'); }
}

async function cancelarPedido(id) {
  if (!confirm('Cancelar pedido #' + id + '? O estoque sera devolvido.')) return;
  try {
    await adminFetch('/pedidos/' + id + '/cancelar', { method: 'PATCH' });
    toast('Pedido cancelado');
    fecharModal();
    await carregarPedidos(true);
  } catch (err) { toast(err.message, 'erro'); }
}

function fecharModal() { document.getElementById('modal-pedido').classList.add('hidden'); }
window.fecharModal = fecharModal;
window.avancarStatus = avancarStatus;
window.cancelarPedido = cancelarPedido;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('pedidos');

  // Botao de som
  const btnSom = document.getElementById('btn-som');
  const somAtivo = localStorage.getItem('som_ativo') === '1';
  btnSom.textContent = 'Som: ' + (somAtivo ? 'ON' : 'OFF');
  if (somAtivo) {
    try { audioCtx = new (window.AudioContext || window.webkitAudioContext)(); } catch {}
  }
  btnSom.onclick = () => {
    if (localStorage.getItem('som_ativo') === '1') {
      localStorage.setItem('som_ativo', '0');
      btnSom.textContent = 'Som: OFF';
      audioCtx = null;
    } else {
      try {
        audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        localStorage.setItem('som_ativo', '1');
        btnSom.textContent = 'Som: ON';
        tocarSom();
        toast('Som ativado!');
      } catch { toast('Nao foi possivel ativar o som', 'erro'); }
    }
  };

  carregarPedidos(true);
  // Auto-refresh 15s, pausado durante drag
  setInterval(() => { if (!arrastando) carregarPedidos(true); }, 15000);
});
'@

# ----- PRODUTOS -----
New-File "public/admin/produtos.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Produtos - Doce Gula Admin</title>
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
          <h1>Produtos</h1>
          <p class="subtitulo">Gerencie o catalogo</p>
        </div>
        <button class="btn-admin btn-admin-primary" onclick="abrirFormulario()">+ Novo produto</button>
      </div>

      <div class="tabela-wrap">
        <table>
          <thead>
            <tr>
              <th>Produto</th>
              <th>Categoria</th>
              <th>Preco</th>
              <th>Estoque</th>
              <th>Status</th>
              <th>Acoes</th>
            </tr>
          </thead>
          <tbody id="tbody-produtos"><tr><td colspan="6" class="vazio">Carregando...</td></tr></tbody>
        </table>
      </div>
    </main>
  </div>

  <div id="modal-form" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharFormulario()">X</button>
      <h2 id="form-titulo">Novo produto</h2>
      <form class="form-admin" id="form-produto">
        <input type="hidden" id="form-id">
        <label>Nome <input type="text" id="form-nome" required></label>
        <label>Descricao <textarea id="form-descricao" rows="2"></textarea></label>
        <div class="row">
          <label>Preco (R$) <input type="number" id="form-preco" step="0.01" min="0" required></label>
          <label>Estoque <input type="number" id="form-estoque" min="0" value="0"></label>
        </div>
        <label>Categoria
          <select id="form-categoria"><option value="">Sem categoria</option></select>
        </label>
        <label>Imagem <input type="file" id="form-imagem" accept="image/jpeg,image/png,image/webp"></label>
        <div id="preview-imagem" style="display:none;margin:.5rem 0"><img id="preview-img" style="max-width:120px;border-radius:8px"></div>
        <label style="flex-direction:row;align-items:center;gap:.5rem;font-weight:500">
          <input type="checkbox" id="form-ativo" checked style="width:auto"> Ativo no catalogo
        </label>
        <button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>
      </form>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-produtos.js"></script>
</body>
</html>
'@

New-File "public/js/admin-produtos.js" @'
let categorias = [];
let produtos = [];

async function carregarTudo() {
  try {
    const [cats, prods] = await Promise.all([
      adminFetch('/categorias/todas'),
      adminFetch('/produtos/admin/todos')
    ]);
    categorias = cats.categorias;
    produtos = prods.produtos;
    renderTabela();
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
      '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="editar(' + p.id + ')">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="toggleAtivo(' + p.id + ')">' + (p.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" onclick="deletar(' + p.id + ')">Excluir</button>' +
      '</div></td></tr>';
  }).join('');
}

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

async function toggleAtivo(id) {
  try {
    await adminFetch('/produtos/' + id + '/ativo', { method: 'PATCH' });
    toast('Status alterado');
    await carregarTudo();
  } catch (err) { toast(err.message, 'erro'); }
}

async function deletar(id) {
  if (!confirm('Excluir este produto? Essa acao nao pode ser desfeita.')) return;
  try {
    await adminFetch('/produtos/' + id, { method: 'DELETE' });
    toast('Produto excluido');
    await carregarTudo();
  } catch (err) { toast(err.message, 'erro'); }
}

window.abrirFormulario = abrirFormulario;
window.fecharFormulario = fecharFormulario;
window.editar = editar;
window.toggleAtivo = toggleAtivo;
window.deletar = deletar;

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
    } catch (err) { toast(err.message, 'erro'); }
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

# ----- CATEGORIAS -----
New-File "public/admin/categorias.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Categorias - Doce Gula Admin</title>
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
          <h1>Categorias</h1>
          <p class="subtitulo">Organize o catalogo</p>
        </div>
        <button class="btn-admin btn-admin-primary" onclick="abrirForm()">+ Nova categoria</button>
      </div>

      <div class="tabela-wrap">
        <table>
          <thead>
            <tr><th>Nome</th><th>Ordem</th><th>Status</th><th>Acoes</th></tr>
          </thead>
          <tbody id="tbody-cats"><tr><td colspan="4" class="vazio">Carregando...</td></tr></tbody>
        </table>
      </div>
    </main>
  </div>

  <div id="modal-form" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharForm()">X</button>
      <h2 id="form-titulo">Nova categoria</h2>
      <form class="form-admin" id="form-cat">
        <input type="hidden" id="form-id">
        <label>Nome <input type="text" id="form-nome" required></label>
        <label>Ordem de exibicao <input type="number" id="form-ordem" value="0"></label>
        <button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>
      </form>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>

  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-categorias.js"></script>
</body>
</html>
'@

New-File "public/js/admin-categorias.js" @'
let cats = [];

async function carregar() {
  try {
    const data = await adminFetch('/categorias/todas');
    cats = data.categorias;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-cats');
  if (cats.length === 0) { tbody.innerHTML = '<tr><td colspan="4" class="vazio">Nenhuma categoria</td></tr>'; return; }
  tbody.innerHTML = cats.map(c =>
    '<tr>' +
    '<td><strong>' + c.nome + '</strong></td>' +
    '<td>' + c.ordem + '</td>' +
    '<td><span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (c.ativo ? 'Ativa' : 'Inativa') + '</span></td>' +
    '<td><div class="acoes">' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="editar(' + c.id + ')">Editar</button>' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="toggle(' + c.id + ')">' + (c.ativo ? 'Desativar' : 'Ativar') + '</button>' +
    '<button class="btn-admin btn-admin-danger btn-admin-sm" onclick="deletar(' + c.id + ')">Excluir</button>' +
    '</div></td></tr>'
  ).join('');
}

function abrirForm(cat) {
  if (cat) {
    document.getElementById('form-titulo').textContent = 'Editar categoria';
    document.getElementById('form-id').value = cat.id;
    document.getElementById('form-nome').value = cat.nome;
    document.getElementById('form-ordem').value = cat.ordem;
  } else {
    document.getElementById('form-titulo').textContent = 'Nova categoria';
    document.getElementById('form-cat').reset();
    document.getElementById('form-id').value = '';
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }

function editar(id) {
  const c = cats.find(x => x.id === id);
  if (c) abrirForm(c);
}

async function toggle(id) {
  try { await adminFetch('/categorias/' + id + '/ativo', { method: 'PATCH' }); toast('Alterado'); await carregar(); }
  catch (err) { toast(err.message, 'erro'); }
}

async function deletar(id) {
  if (!confirm('Excluir esta categoria?')) return;
  try { await adminFetch('/categorias/' + id, { method: 'DELETE' }); toast('Excluida'); await carregar(); }
  catch (err) { toast(err.message, 'erro'); }
}

window.abrirForm = abrirForm;
window.fecharForm = fecharForm;
window.editar = editar;
window.toggle = toggle;
window.deletar = deletar;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('categorias');

  document.getElementById('form-cat').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      nome: document.getElementById('form-nome').value.trim(),
      ordem: Number(document.getElementById('form-ordem').value) || 0
    };
    try {
      if (id) { await adminFetch('/categorias/' + id, { method: 'PUT', body }); toast('Categoria atualizada'); }
      else { await adminFetch('/categorias', { method: 'POST', body }); toast('Categoria criada'); }
      fecharForm();
      await carregar();
    } catch (err) { toast(err.message, 'erro'); }
  });

  carregar();
});
'@

Write-Host ""
Write-Host "Etapa 5B concluida: 9 arquivos (1 atualizado + 8 novos)." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra http://localhost:3000/admin/ e explore!" -ForegroundColor Yellow