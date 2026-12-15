# fix-admin-common.ps1 - Reescreve admin-common.js limpo e funcional
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$js = @'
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

function renderSidebar(ativo) {
  const el = document.getElementById('sidebar');
  if (!el) { console.error('[renderSidebar] #sidebar nao existe no HTML'); return; }
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: 'D', key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: 'P', key: 'pedidos' },
    { href: '/admin/cozinha.html', label: 'Modo cozinha', icon: 'K', key: 'cozinha' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' },
    { href: '/admin/entregas.html', label: 'Bairros', icon: 'B', key: 'entregas' },
    { href: '/admin/configuracoes.html', label: 'Configura\u00e7\u00f5es', icon: 'G', key: 'config' },
    { href: '/admin/conta.html', label: 'Minha conta', icon: 'A', key: 'conta' }
  ];
  const user = getUsuario();
  el.innerHTML =
    '<div class="sidebar-logo">Doce Gula <span>admin</span></div>' +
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
'@

$path = Join-Path (Get-Location) "public\js\admin-common.js"
[System.IO.File]::WriteAllText($path, $js, $utf8)
Write-Host "OK  public/js/admin-common.js reescrito (limpo)" -ForegroundColor Green
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra F12 (Console) no navegador" -ForegroundColor Yellow
Write-Host "  3) Va em /admin/ com Ctrl+Shift+R" -ForegroundColor Yellow
Write-Host "  4) Depois va em /admin/configuracoes.html com Ctrl+Shift+R" -ForegroundColor Yellow
Write-Host "  5) A sidebar deve aparecer nas DUAS paginas" -ForegroundColor Yellow