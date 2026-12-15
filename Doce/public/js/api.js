const API_BASE = '/api';

function getToken() { return localStorage.getItem('token'); }
function setToken(t) { localStorage.setItem('token', t); }
function getRefreshToken() { return localStorage.getItem('refresh_token'); }
function setRefreshToken(t) { localStorage.setItem('refresh_token', t); }
function getUsuario() { try { return JSON.parse(localStorage.getItem('usuario') || 'null'); } catch { return null; } }
function setUsuario(u) { localStorage.setItem('usuario', JSON.stringify(u)); }
function logout() {
  const rt = getRefreshToken();
  if (rt) {
    fetch(API_BASE + '/auth/logout', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh_token: rt })
    }).catch(() => {});
  }
  localStorage.removeItem('token');
  localStorage.removeItem('refresh_token');
  localStorage.removeItem('usuario');
}

let refreshPromessa = null;
async function tentarRefresh() {
  if (refreshPromessa) return refreshPromessa;
  const rt = getRefreshToken();
  if (!rt) return null;
  refreshPromessa = (async () => {
    try {
      const res = await fetch(API_BASE + '/auth/refresh', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: rt })
      });
      if (!res.ok) { logout(); return null; }
      const data = await res.json();
      setToken(data.token);
      if (data.user) setUsuario(data.user);
      return data.token;
    } catch { return null; }
    finally { setTimeout(() => { refreshPromessa = null; }, 500); }
  })();
  return refreshPromessa;
}

async function apiFetch(path, options = {}, _tentou = false) {
  const headers = Object.assign({}, options.headers || {});
  const token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;
  if (options.body && !(options.body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch(API_BASE + path, Object.assign({}, options, { headers }));

  // 401 -> tenta refresh, refaz uma vez
  if (res.status === 401 && !_tentou && getRefreshToken()) {
    const novo = await tentarRefresh();
    if (novo) return apiFetch(path, options, true);
    logout();
  }

  let data = null;
  const ct = res.headers.get('content-type') || '';
  if (ct.includes('application/json')) data = await res.json();
  if (!res.ok) throw new Error((data && data.erro) || ('Erro ' + res.status));
  return data;
}

function toast(mensagem, tipo) {
  let el = document.getElementById('toast');
  if (!el) { el = document.createElement('div'); el.id = 'toast'; el.className = 'toast hidden'; document.body.appendChild(el); }
  const t = tipo || 'sucesso';
  const icones = { sucesso: 'OK', erro: 'X', aviso: '!' };
  el.innerHTML = '<span class="toast-icone">' + (icones[t] || 'OK') + '</span><span>' + mensagem + '</span>';
  el.className = 'toast ' + t;
  setTimeout(() => { el.className = 'toast hidden'; }, 3000);
}
// Helper global: config publica (tempo estimado, pedido minimo, etc)
let _configCache = null;
async function getConfig() {
  if (_configCache) return _configCache;
  try {
    _configCache = await apiFetch('/config/publica');
    return _configCache;
  } catch { return {}; }
}