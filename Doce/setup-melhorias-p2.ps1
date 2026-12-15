# setup-melhorias-p2.ps1 - Loading em botoes + Kanban mobile
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- admin-common.js: helper setLoading ----------
New-File "public/js/admin-common.js" @'
function getToken() { return localStorage.getItem('token'); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function logout() {
  const rt = getRefreshToken();
  if (rt) fetch('/api/auth/logout', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: rt }) }).catch(() => {});
  localStorage.removeItem('token'); localStorage.removeItem('refresh_token'); localStorage.removeItem('usuario');
  location.href = '/admin/login.html';
}

let _refreshPromessa = null;
async function _tentarRefresh() {
  if (_refreshPromessa) return _refreshPromessa;
  const rt = getRefreshToken();
  if (!rt) return null;
  _refreshPromessa = (async () => {
    try {
      const res = await fetch('/api/auth/refresh', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: rt }) });
      if (!res.ok) { logout(); return null; }
      const data = await res.json();
      localStorage.setItem('token', data.token);
      if (data.user) localStorage.setItem('usuario', JSON.stringify(data.user));
      return data.token;
    } catch { return null; }
    finally { setTimeout(() => { _refreshPromessa = null; }, 500); }
  })();
  return _refreshPromessa;
}

async function adminFetch(path, options = {}, _tentou = false) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch('/api' + path, Object.assign({}, options, { headers }));
  if (res.status === 401 && !_tentou && getRefreshToken()) {
    const novo = await _tentarRefresh();
    if (novo) return adminFetch(path, options, true);
    logout(); return;
  }
  let data = null;
  const ct = res.headers.get('content-type') || '';
  if (ct.includes('application/json')) data = await res.json();
  if (!res.ok) {
    if (res.status === 401 || res.status === 403) { logout(); return; }
    throw new Error((data && data.erro) || ('Erro ' + res.status));
  }
  return data;
}

function guardAdmin() {
  const user = getUsuario();
  if (!user || user.role !== 'admin') { location.href = '/admin/login.html'; return false; }
  return true;
}

function renderSidebar(ativo) {
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: 'D', key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: 'P', key: 'pedidos' },
    { href: '/admin/cozinha.html', label: 'Modo cozinha', icon: 'K', key: 'cozinha' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' },
    { href: '/admin/conta.html', label: 'Minha conta', icon: 'A', key: 'conta' }
  ];
  const el = document.getElementById('sidebar');
  if (!el) return;
  const user = getUsuario();
  el.innerHTML =
    '<div class="sidebar-logo">Doce Gula <span>admin</span></div>' +
    '<nav class="sidebar-nav">' +
    links.map(l => '<a href="' + l.href + '" class="' + (l.key === ativo ? 'active' : '') + '"><span class="nav-icone">' + l.icon + '</span> ' + l.label + '</a>').join('') +
    '</nav>' +
    '<div class="sidebar-footer"><div class="sidebar-user">' + (user ? user.nome : 'Admin') + '</div><button class="btn-sair">Sair</button></div>';
  el.querySelector('.btn-sair').addEventListener('click', logout);
}

function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  el.textContent = mensagem;
  el.className = 'toast ' + (tipo || 'sucesso');
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}

function fmtPreco(v) { return 'R$ ' + Number(v).toFixed(2).replace('.', ','); }
function fmtData(s) { return new Date(s).toLocaleString('pt-BR'); }

// Helper de loading para botoes
function setLoading(btn, loading, textoLoading) {
  if (!btn) return;
  if (loading) {
    if (!btn.dataset.textoOriginal) btn.dataset.textoOriginal = btn.textContent;
    btn.disabled = true;
    btn.classList.add('loading');
    if (textoLoading) btn.textContent = textoLoading;
  } else {
    btn.disabled = false;
    btn.classList.remove('loading');
    if (btn.dataset.textoOriginal) btn.textContent = btn.dataset.textoOriginal;
  }
}
window.setLoading = setLoading;

document.addEventListener('click', (e) => {
  if (e.target.closest('.btn-fechar')) {
    const modal = e.target.closest('.modal-overlay');
    if (modal) modal.classList.add('hidden');
  }
  if (e.target.matches('.btn-sair')) { e.preventDefault(); logout(); }
});

window.logout = logout;
'@

# ---------- admin.css: estilos de loading + kanban mobile ----------
# Reaproveita o admin.css existente e adiciona secoes novas
$adminCssPath = Join-Path (Get-Location) "public\css\admin.css"
$cssAtual = Get-Content $adminCssPath -Raw

# Remove bloco antigo de loading/kanban-mobile se existir (idempotente)
$cssAtual = $cssAtual -replace '(?s)/\* === LOADING BOTOES === \*/.*?(?=/\* ===|$)', ''
$cssAtual = $cssAtual -replace '(?s)/\* === KANBAN MOBILE === \*/.*?(?=/\* ===|$)', ''

$cssNovo = @'

/* === LOADING BOTOES === */
.btn-admin.loading,
.btn-sair.loading,
.cz-btn-avancar.loading,
.btn-mini.loading {
  position: relative;
  color: transparent !important;
  pointer-events: none;
}
.btn-admin.loading::after,
.cz-btn-avancar.loading::after {
  content: "";
  position: absolute;
  top: 50%;
  left: 50%;
  width: 16px;
  height: 16px;
  margin: -8px 0 0 -8px;
  border: 2px solid rgba(255,255,255,.35);
  border-top-color: #fff;
  border-radius: 50%;
  animation: spin .6s linear infinite;
}
.btn-admin-sec.loading::after {
  border-color: rgba(46,26,22,.2);
  border-top-color: var(--texto);
}
@keyframes spin { to { transform: rotate(360deg); } }

/* === KANBAN MOBILE === */
.kanban-mobile {
  display: none;
  flex-direction: column;
  gap: .75rem;
}
.kanban-mobile-card {
  background: white;
  border-radius: 12px;
  padding: 1rem;
  box-shadow: 0 1px 3px rgba(0,0,0,.06);
  border-left: 4px solid var(--primaria);
  display: flex;
  flex-direction: column;
  gap: .5rem;
}
.kanban-mobile-card.tempo-medio { border-left-color: var(--aviso); background: #FFFDF5; }
.kanban-mobile-card.tempo-velho { border-left-color: var(--erro); background: #FFF8F8; }
.kanban-mobile-header { display: flex; justify-content: space-between; align-items: center; gap: .5rem; }
.kanban-mobile-id { font-family: Fraunces, serif; font-weight: 900; color: var(--primaria); font-size: 1.1rem; }
.kanban-mobile-tempo { font-size: .8rem; font-weight: 700; padding: .2rem .55rem; border-radius: 999px; background: #F0F0F3; color: var(--texto-sec); }
.tempo-medio .kanban-mobile-tempo { background: #FFF2D9; color: var(--aviso); }
.tempo-velho .kanban-mobile-tempo { background: #F5E5E5; color: var(--erro); }
.kanban-mobile-status { font-size: .75rem; text-transform: uppercase; letter-spacing: .04em; font-weight: 700; color: var(--texto-sec); }
.kanban-mobile-info { font-size: .9rem; color: var(--texto); }
.kanban-mobile-info strong { font-weight: 700; }
.kanban-mobile-acoes { display: flex; gap: .5rem; margin-top: .35rem; }
.kanban-mobile-acoes .btn-admin { flex: 1; padding: .85rem; font-size: .95rem; }
.kanban-mobile-vazio { text-align: center; padding: 3rem 1rem; color: var(--texto-sec); }

@media (max-width: 899px) {
  .kanban { display: none !important; }
  .kanban-mobile { display: flex; }
}
'@

if (-not $cssAtual.Contains('/* === LOADING BOTOES === */')) {
    [System.IO.File]::WriteAllText($adminCssPath, $cssAtual + $cssNovo, $utf8)
    Write-Host "OK  public/css/admin.css (loading + kanban mobile)" -ForegroundColor Green
} else {
    Write-Host "OK  public/css/admin.css (ja atualizado)" -ForegroundColor Green
}

# ---------- admin-pedidos.js: renderizacao dual (kanban + mobile) ----------
New-File "public/js/admin-pedidos.js" @'
const COLUNAS = [
  { key: 'PENDENTE', label: 'Novo' },
  { key: 'CONFIRMADO', label: 'Confirmado' },
  { key: 'EM_PREPARO', label: 'Em preparo' },
  { key: 'PRONTO', label: 'Pronto' },
  { key: 'SAIU_ENTREGA', label: 'Saiu entrega' },
  { key: 'ENTREGUE', label: 'Entregue' }
];

const PROXIMO = {
  PENDENTE: 'CONFIRMADO',
  CONFIRMADO: 'EM_PREPARO',
  EM_PREPARO: 'PRONTO',
  PRONTO: 'SAIU_ENTREGA',
  SAIU_ENTREGA: 'ENTREGUE'
};

const LABEL_PROXIMO = {
  PENDENTE: 'Confirmar',
  CONFIRMADO: 'Iniciar preparo',
  EM_PREPARO: 'Marcar pronto',
  PRONTO: 'Saiu pra entrega',
  SAIU_ENTREGA: 'Marcar entregue'
};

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
    renderMobile();
  } catch (err) {
    if (!silencioso) toast(err.message, 'erro');
  }
}

function renderKanban() {
  const kanban = document.getElementById('kanban');
  if (!kanban) return;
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
        toast('Pedido #' + id + ' movido');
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
    '<div class="kanban-card-itens">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + ' - ' + p.forma_pagamento + '</div>' +
    '</div>';
}

function renderMobile() {
  const container = document.getElementById('kanban-mobile');
  if (!container) return;
  const ativos = pedidosCache
    .filter(p => ['PENDENTE', 'CONFIRMADO', 'EM_PREPARO', 'PRONTO', 'SAIU_ENTREGA'].includes(p.status))
    .sort((a, b) => {
      const prio = { PENDENTE: 0, CONFIRMADO: 1, EM_PREPARO: 2, PRONTO: 3, SAIU_ENTREGA: 4 };
      const pa = prio[a.status] ?? 9;
      const pb = prio[b.status] ?? 9;
      if (pa !== pb) return pa - pb;
      return new Date(a.criado_em) - new Date(b.criado_em);
    });

  if (ativos.length === 0) {
    container.innerHTML = '<p class="kanban-mobile-vazio">Nenhum pedido ativo no momento.</p>';
    return;
  }

  container.innerHTML = ativos.map(p => {
    const cls = classeTempo(p.criado_em, p.status);
    const col = COLUNAS.find(c => c.key === p.status);
    const labelStatus = col ? col.label : p.status;
    const proximo = PROXIMO[p.status];
    const labelProximo = LABEL_PROXIMO[p.status] || 'Avancar';
    return '<div class="kanban-mobile-card tempo-' + cls + '" data-id="' + p.id + '">' +
      '<div class="kanban-mobile-header">' +
      '<span class="kanban-mobile-id">#' + p.id + '</span>' +
      '<span class="kanban-mobile-tempo">' + tempoDesde(p.criado_em) + '</span>' +
      '</div>' +
      '<span class="kanban-mobile-status">' + labelStatus + '</span>' +
      '<p class="kanban-mobile-info"><strong>' + (p.cliente_nome || 'Cliente') + '</strong> - ' + fmtPreco(p.total) + '</p>' +
      '<p class="kanban-mobile-info">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + '</p>' +
      '<div class="kanban-mobile-acoes">' +
      (proximo ? '<button class="btn-admin btn-admin-primary" data-avancar="' + p.id + '" data-status="' + p.status + '">' + labelProximo + '</button>' : '') +
      '<button class="btn-admin btn-admin-sec" data-detalhes="' + p.id + '">Detalhes</button>' +
      '</div></div>';
  }).join('');

  container.querySelectorAll('[data-avancar]').forEach(btn => {
    btn.addEventListener('click', async () => {
      const id = Number(btn.dataset.avancar);
      const status = btn.dataset.status;
      const proximo = PROXIMO[status];
      if (!proximo) return;
      setLoading(btn, true, 'Salvando...');
      try {
        await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
        toast('Pedido #' + id + ' avancado');
        await carregarPedidos(true);
      } catch (err) {
        toast(err.message, 'erro');
        setLoading(btn, false);
      }
    });
  });

  container.querySelectorAll('[data-detalhes]').forEach(btn => {
    btn.addEventListener('click', () => abrirModal(Number(btn.dataset.detalhes)));
  });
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
      '<p style="margin-bottom:1rem;color:#666"><strong>' + (p.cliente ? p.cliente.nome : 'Cliente') + '</strong> - ' + fmtData(p.criado_em) + '</p>' +
      '<p><strong>Status:</strong> ' + p.status + '</p>' +
      '<p><strong>Pagamento:</strong> ' + p.forma_pagamento + '</p>' +
      endereco +
      (p.observacao ? '<p style="margin:.5rem 0"><strong>Obs:</strong> ' + p.observacao + '</p>' : '') +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      itensHtml +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      '<div style="display:flex;justify-content:space-between;font-size:1.1rem"><strong>Total</strong><strong style="color:#C9184A">' + fmtPreco(p.total) + '</strong></div>' +
      '<div style="display:flex;gap:.5rem;margin-top:1.5rem;flex-wrap:wrap">' +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' ? '<button class="btn-admin btn-admin-primary" id="modal-btn-avancar" onclick="avancarStatus(' + p.id + ',\'' + p.status + '\')">Avancar status</button>' : '') +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' && p.status !== 'SAIU_ENTREGA' ? '<button class="btn-admin btn-admin-danger" id="modal-btn-cancelar" onclick="cancelarPedido(' + p.id + ')">Cancelar</button>' : '') +
      '</div>';
    document.getElementById('modal-pedido').classList.remove('hidden');
  } catch (err) { toast(err.message, 'erro'); }
}

async function avancarStatus(id, statusAtual) {
  const proximo = PROXIMO[statusAtual];
  if (!proximo) return;
  const btn = document.getElementById('modal-btn-avancar');
  setLoading(btn, true, 'Salvando...');
  try {
    await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    toast('Pedido #' + id + ' avancado');
    fecharModal();
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

async function cancelarPedido(id) {
  if (!confirm('Cancelar pedido #' + id + '? O estoque sera devolvido.')) return;
  const btn = document.getElementById('modal-btn-cancelar');
  setLoading(btn, true, 'Cancelando...');
  try {
    await adminFetch('/pedidos/' + id + '/cancelar', { method: 'PATCH' });
    toast('Pedido cancelado');
    fecharModal();
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

function fecharModal() { document.getElementById('modal-pedido').classList.add('hidden'); }
window.fecharModal = fecharModal;
window.avancarStatus = avancarStatus;
window.cancelarPedido = cancelarPedido;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('pedidos');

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
  setInterval(() => { if (!arrastando) carregarPedidos(true); }, 15000);
});
'@

# ---------- admin/pedidos.html: adicionar container mobile ----------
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
          <p class="subtitulo">Arraste os cards para mudar o status (desktop) ou use os botoes (mobile)</p>
        </div>
        <div style="display:flex;gap:.5rem">
          <button class="btn-admin btn-admin-sec" id="btn-som" type="button">Som: OFF</button>
          <button class="btn-admin btn-admin-sec" onclick="location.reload()" type="button">Atualizar</button>
        </div>
      </div>

      <div class="kanban" id="kanban"></div>
      <div class="kanban-mobile" id="kanban-mobile"></div>
    </main>
  </div>

  <div id="modal-pedido" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharModal()" type="button">X</button>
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

# ---------- admin-produtos.js: loading nos botoes ----------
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
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + p.id + '" type="button">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + p.id + '" type="button">' + (p.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + p.id + '" type="button">Excluir</button>' +
      '</div></td></tr>';
  }).join('');

  tbody.querySelectorAll('[data-editar]').forEach(btn => btn.addEventListener('click', () => editar(Number(btn.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(btn => btn.addEventListener('click', () => toggleAtivo(Number(btn.dataset.toggle), btn)));
  tbody.querySelectorAll('[data-deletar]').forEach(btn => btn.addEventListener('click', () => deletar(Number(btn.dataset.deletar), btn)));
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

# ---------- admin-categorias.js: loading nos botoes ----------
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
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + c.id + '" type="button">Editar</button>' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + c.id + '" type="button">' + (c.ativo ? 'Desativar' : 'Ativar') + '</button>' +
    '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + c.id + '" type="button">Excluir</button>' +
    '</div></td></tr>'
  ).join('');

  tbody.querySelectorAll('[data-editar]').forEach(btn => btn.addEventListener('click', () => editar(Number(btn.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(btn => btn.addEventListener('click', () => toggle(Number(btn.dataset.toggle), btn)));
  tbody.querySelectorAll('[data-deletar]').forEach(btn => btn.addEventListener('click', () => deletar(Number(btn.dataset.deletar), btn)));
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

function editar(id) { const c = cats.find(x => x.id === id); if (c) abrirForm(c); }

async function toggle(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/categorias/' + id + '/ativo', { method: 'PATCH' });
    toast('Alterado');
    await carregar();
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir esta categoria?')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/categorias/' + id, { method: 'DELETE' });
    toast('Excluida');
    await carregar();
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

window.abrirForm = abrirForm;
window.fecharForm = fecharForm;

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
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) { await adminFetch('/categorias/' + id, { method: 'PUT', body }); toast('Categoria atualizada'); }
      else { await adminFetch('/categorias', { method: 'POST', body }); toast('Categoria criada'); }
      fecharForm();
      await carregar();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });

  carregar();
});
'@

# ---------- admin-cupons.js: loading nos botoes ----------
New-File "public/js/admin-cupons.js" @'
let cupons = [];

async function carregar() {
  try {
    const data = await adminFetch('/cupons');
    cupons = data.cupons;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-cupons');
  if (cupons.length === 0) { tbody.innerHTML = '<tr><td colspan="8" class="vazio">Nenhum cupom. Crie o primeiro!</td></tr>'; return; }
  tbody.innerHTML = cupons.map(c => {
    const valor = c.tipo === 'percentual' ? c.valor + '%' : fmtPreco(c.valor);
    const usos = c.usos_maximos !== null ? c.usos_atuais + '/' + c.usos_maximos : c.usos_atuais + '/infinito';
    const validade = c.validade ? new Date(c.validade).toLocaleDateString('pt-BR') : 'sem validade';
    return '<tr>' +
      '<td><strong>' + c.codigo + '</strong></td>' +
      '<td>' + (c.tipo === 'percentual' ? 'Percentual' : 'Fixo') + '</td>' +
      '<td><strong>' + valor + '</strong></td>' +
      '<td>' + fmtPreco(c.minimo_compra) + '</td>' +
      '<td>' + validade + '</td>' +
      '<td>' + usos + '</td>' +
      '<td><span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (c.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
      '<td><div class="acoes">' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + c.id + '" type="button">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + c.id + '" type="button">' + (c.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + c.id + '" type="button">Excluir</button>' +
      '</div></td></tr>';
  }).join('');

  tbody.querySelectorAll('[data-editar]').forEach(btn => btn.addEventListener('click', () => editar(Number(btn.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(btn => btn.addEventListener('click', () => toggle(Number(btn.dataset.toggle), btn)));
  tbody.querySelectorAll('[data-deletar]').forEach(btn => btn.addEventListener('click', () => deletar(Number(btn.dataset.deletar), btn)));
}

function abrirForm(c) {
  if (c) {
    document.getElementById('form-titulo').textContent = 'Editar cupom';
    document.getElementById('form-id').value = c.id;
    document.getElementById('form-codigo').value = c.codigo;
    document.getElementById('form-tipo').value = c.tipo;
    document.getElementById('form-valor').value = c.valor;
    document.getElementById('form-minimo').value = c.minimo_compra;
    document.getElementById('form-max').value = c.usos_maximos || '';
    document.getElementById('form-validade').value = c.validade ? new Date(c.validade).toISOString().slice(0, 16) : '';
  } else {
    document.getElementById('form-titulo').textContent = 'Novo cupom';
    document.getElementById('form-cupom').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-minimo').value = 0;
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }
function editar(id) { const c = cupons.find(x => x.id === id); if (c) abrirForm(c); }

async function toggle(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/cupons/' + id + '/ativo', { method: 'PATCH' });
    toast('Alterado');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir este cupom?')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/cupons/' + id, { method: 'DELETE' });
    toast('Excluido');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

window.abrirForm = abrirForm;
window.fecharForm = fecharForm;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('cupons');
  document.getElementById('form-cupom').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      codigo: document.getElementById('form-codigo').value.trim(),
      tipo: document.getElementById('form-tipo').value,
      valor: Number(document.getElementById('form-valor').value),
      minimo_compra: Number(document.getElementById('form-minimo').value) || 0,
      usos_maximos: document.getElementById('form-max').value ? Number(document.getElementById('form-max').value) : null,
      validade: document.getElementById('form-validade').value || null
    };
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) { await adminFetch('/cupons/' + id, { method: 'PUT', body }); toast('Cupom atualizado'); }
      else { await adminFetch('/cupons', { method: 'POST', body }); toast('Cupom criado'); }
      fecharForm();
      await carregar();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });
  carregar();
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Melhorias Parte 2 aplicadas!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Helper setLoading() em admin-common.js" -ForegroundColor White
Write-Host "  2. CSS de loading (spinner) nos botoes" -ForegroundColor White
Write-Host "  3. Kanban mobile (lista vertical com botao Avancar)" -ForegroundColor White
Write-Host "  4. Loading em Salvar (produtos, categorias, cupons)" -ForegroundColor White
Write-Host "  5. Loading em Avancar/Cancelar no modal de pedidos" -ForegroundColor White
Write-Host "  6. Loading em Ativar/Desativar/Excluir nas tabelas" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) No desktop, redimensione a janela ou use DevTools (Ctrl+Shift+M) para ver o Kanban mobile" -ForegroundColor Yellow
Write-Host "  3) npm test" -ForegroundColor Yellow