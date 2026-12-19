function getToken() { return localStorage.getItem('token'); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }

function logout() {
  const rt = getRefreshToken();
  if (rt) fetch('/api/auth/logout', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: rt }) }).catch(() => {});
  localStorage.removeItem('token');
  localStorage.removeItem('refresh_token');
  localStorage.removeItem('usuario');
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
    logout();
    return;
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

const NAV_ICONS = {
  dashboard: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>',
  pedidos: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="M9 12h6M9 16h4"/></svg>',
  cozinha: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 13.87A4 4 0 0 1 7.41 6a5.11 5.11 0 0 1 1.05-1.54 5 5 0 0 1 7.08 0A5.11 5.11 0 0 1 16.59 6 4 4 0 0 1 18 13.87V21H6Z"/><path d="M6 17h12"/></svg>',
  produtos: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16.5 9.4 7.55 4.24"/><path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/><polyline points="3.27 6.96 12 12.01 20.73 6.96"/><line x1="12" y1="22.08" x2="12" y2="12"/></svg>',
  categorias: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z"/><circle cx="7.5" cy="7.5" r="1.5" fill="currentColor"/></svg>',
  cupons: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="7.5" cy="7.5" r="2.5"/><circle cx="16.5" cy="16.5" r="2.5"/><path d="M19 5 5 19"/></svg>',
  entregas: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>',
  config: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" x2="4" y1="21" y2="14"/><line x1="4" x2="4" y1="10" y2="3"/><line x1="12" x2="12" y1="21" y2="12"/><line x1="12" x2="12" y1="8" y2="3"/><line x1="20" x2="20" y1="21" y2="16"/><line x1="20" x2="20" y1="12" y2="3"/><line x1="2" x2="6" y1="14" y2="14"/><line x1="10" x2="14" y1="8" y2="8"/><line x1="18" x2="22" y1="16" y2="16"/></svg>',
  conta: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>'
};
function renderSidebar(ativo) {
  const el = document.getElementById('sidebar');
  if (!el) { console.error('[renderSidebar] #sidebar nao existe no HTML'); return; }
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: NAV_ICONS.dashboard, key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: NAV_ICONS.pedidos, key: 'pedidos' },
    { href: '/admin/cozinha.html', label: 'Modo cozinha', icon: NAV_ICONS.cozinha, key: 'cozinha' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: NAV_ICONS.produtos, key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: NAV_ICONS.categorias, key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: NAV_ICONS.cupons, key: 'cupons' },
    { href: '/admin/entregas.html', label: 'Bairros', icon: NAV_ICONS.entregas, key: 'entregas' },
    { href: '/admin/configuracoes.html', label: 'Configura\u00e7\u00f5es', icon: NAV_ICONS.config, key: 'config' },
    { href: '/admin/conta.html', label: 'Minha conta', icon: NAV_ICONS.conta, key: 'conta' }
  ];
  const user = getUsuario();
  el.innerHTML =
    '<div class="sidebar-logo"><svg class="logo-hat" viewBox="0 0 100 100" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><g transform="rotate(-12 54 47)"><path d="M32 62 C20 62 14 50 22 42 C14 34 18 20 32 22 C34 10 48 6 56 12 C62 4 76 8 78 22 C90 22 94 36 86 44 C94 52 86 62 68 62 Z"/><path d="M36 62 L36 84 C36 88 39 90 43 90 L57 90 C61 90 64 88 64 84 L64 62"/><path d="M36 72 L64 72" stroke-width="2.5"/></g></svg><span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span><span class="admin-tag">admin</span></div>' +
    '<nav class="sidebar-nav">' +
    links.map(function(l) {
      const cls = l.key === ativo ? 'active' : '';
      return '<a href="' + l.href + '" class="' + cls + '"><span class="nav-icone">' + l.icon + '</span> ' + l.label + '</a>';
    }).join('') +
    '</nav>' +
    '<div class="sidebar-footer"><div class="sidebar-user">' + (user ? user.nome : 'Admin') + '</div><button class="btn-sair" type="button">Sair</button></div>';
  const btn = el.querySelector('.btn-sair');
  if (btn) btn.addEventListener('click', logout);
}

function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  const t = tipo || 'sucesso';
  const icones = { sucesso: 'OK', erro: 'X', aviso: '!' };
  el.innerHTML = '<span class="toast-icone">' + (icones[t] || 'OK') + '</span><span>' + mensagem + '</span>';
  el.className = 'toast ' + t;
  setTimeout(function() { el.className = 'toast hidden'; }, 3000);
}

function fmtPreco(v) { return 'R$ ' + Number(v).toFixed(2).replace('.', ','); }
function fmtData(s) { return new Date(s).toLocaleString('pt-BR'); }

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

document.addEventListener('click', function(e) {
  if (e.target.closest('.btn-fechar')) {
    const modal = e.target.closest('.modal-overlay');
    if (modal) modal.classList.add('hidden');
  }
  if (e.target.matches('.btn-sair')) {
    e.preventDefault();
    logout();
  }
});

window.logout = logout;
window.setLoading = setLoading;