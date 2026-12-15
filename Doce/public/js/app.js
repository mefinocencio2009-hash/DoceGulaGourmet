let categoriasCache = [];
let categoriaAtiva = null;
let buscaAtual = '';

async function carregarCategorias() {
  try {
    const data = await apiFetch('/categorias');
    categoriasCache = data.categorias;
    renderizarCategorias();
  } catch (e) { console.error(e); }
}

const CATEGORY_IMAGES = {
  'Lanches': 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=400&q=80',
  'Doces': 'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?auto=format&fit=crop&w=400&q=80',
  'Bebidas': 'https://images.unsplash.com/photo-1572490122747-3968b75cc699?auto=format&fit=crop&w=400&q=80',
  'Combos': 'https://images.unsplash.com/photo-1572802419224-296b0aeee0d9?auto=format&fit=crop&w=400&q=80'
};

function renderizarCategorias() {
  const el = document.getElementById('categorias');
  if (!el) return;
  el.classList.remove('categorias-pills');
  el.classList.add('categorias-visuais');
  let html = '<button class="cat-visual ' + (categoriaAtiva === null ? 'active' : '') + '" data-cat="" type="button">' +
    '<div class="cat-visual-img" style="background:linear-gradient(135deg,#C9184A,#E8892F)"><span style="color:white;font-size:1.4rem;font-weight:900">DG</span></div>' +
    '<span class="cat-visual-nome">Todas</span></button>';
  html += categoriasCache.map(c => {
    const img = CATEGORY_IMAGES[c.nome] || '';
    const active = categoriaAtiva === c.id ? 'active' : '';
    return '<button class="cat-visual ' + active + '" data-cat="' + c.id + '" type="button">' +
      '<div class="cat-visual-img"' + (img ? ' style="background-image:url(\'' + img + '\')"' : '') + '></div>' +
      '<span class="cat-visual-nome">' + c.nome + '</span></button>';
  }).join('');
  el.innerHTML = html;
  el.querySelectorAll('.cat-visual').forEach(btn => {
    btn.addEventListener('click', () => {
      const v = btn.dataset.cat;
      const novo = v === '' ? null : Number(v);
      categoriaAtiva = (categoriaAtiva === novo) ? null : novo;
      renderizarCategorias();
      carregarProdutos();
    });
  });
}

async function carregarProdutos() {
  const container = document.getElementById('produtos');
  if (!container) return;
  container.innerHTML = renderSkeletonCards(6);
  try {
    let qs = '?';
    if (categoriaAtiva) qs += 'categoria_id=' + categoriaAtiva + '&';
    if (buscaAtual) qs += 'busca=' + encodeURIComponent(buscaAtual);
    const data = await apiFetch('/produtos' + qs);
    if (data.produtos.length === 0) {
      container.innerHTML = renderEmptyState('busca', {
        titulo: buscaAtual ? 'Nenhum resultado' : 'Nenhum produto aqui',
        desc: buscaAtual ? 'Tente buscar por outro termo.' : 'Ainda nao temos produtos nessa categoria.'
      });
      return;
    }
    cacheProdutos(data.produtos);
    container.innerHTML = data.produtos.map(renderProdutoCard).join('');
    container.classList.remove('fade-in');
    void container.offsetWidth;
    container.classList.add('fade-in');
    bindProdutoCards(container);
  } catch (e) {
    container.innerHTML = renderEmptyState('busca', { titulo: 'Erro ao carregar', desc: e.message });
  }
}

async function carregarMaisPedidos() {
  try {
    const data = await apiFetch('/produtos/mais-pedidos?limit=6');
    if (!data.produtos || data.produtos.length === 0) return;
    const section = document.getElementById('mais-pedidos');
    const grid = document.getElementById('mais-pedidos-grid');
    if (!section || !grid) return;
    cacheProdutos(data.produtos);
    grid.innerHTML = data.produtos.map(renderProdutoCard).join('');
    section.classList.remove('hidden');
    bindProdutoCards(grid);
  } catch (e) {}
}

async function mostrarTempoInfo() {
  try {
    const cfg = await getConfig();
    const el = document.getElementById('tempo-info');
    if (el) {
      const partes = [];
      if (cfg.tempo_entrega_min) partes.push('Entrega em ~' + cfg.tempo_entrega_min + ' min');
      if (cfg.tempo_retirada_min) partes.push('Retirada em ~' + cfg.tempo_retirada_min + ' min');
      if (partes.length > 0) {
        el.textContent = partes.join(' \u00b7 ');
        el.classList.remove('hidden');
      }
    }
    const badge = document.getElementById('hero-badge-text');
    if (badge && cfg.tempo_entrega_min) {
      badge.textContent = 'Entrega em ~' + cfg.tempo_entrega_min + 'min';
    }
  } catch {}
}

function configurarHeader() {
  const usuario = getUsuario();
  const nomeEl = document.getElementById('usuario-nome');
  const btnLogin = document.getElementById('btn-login');
  const linkConta = document.getElementById('link-conta');
  if (usuario) {
    nomeEl.textContent = 'Ola, ' + usuario.nome.split(' ')[0] + '!';
    if (linkConta) linkConta.classList.remove('hidden');
    btnLogin.textContent = 'Sair';
    btnLogin.onclick = () => { logout(); location.reload(); };
  } else {
    nomeEl.textContent = '';
    if (linkConta) linkConta.classList.add('hidden');
    btnLogin.textContent = 'Entrar';
    btnLogin.onclick = () => document.getElementById('login-modal').classList.remove('hidden');
  }
}

function configurarCarrinho() {
  const drawer = document.getElementById('carrinho-drawer');
  const overlay = document.getElementById('carrinho-overlay');
  const abrir = () => { drawer.classList.remove('hidden'); overlay.classList.remove('hidden'); carrinho.atualizarUI(); };
  const fechar = () => { drawer.classList.add('hidden'); overlay.classList.add('hidden'); };
  document.getElementById('btn-carrinho').onclick = abrir;
  document.getElementById('fechar-carrinho').onclick = fechar;
  overlay.onclick = fechar;
  document.getElementById('btn-finalizar').onclick = () => {
    if (carrinho.itens().length === 0) return toast('Carrinho vazio', 'erro');
    if (!getUsuario()) { toast('Faca login primeiro', 'erro'); return; }
    location.href = '/checkout.html';
  };
  carrinho.atualizarUI();
}

function configurarLogin() {
  const modal = document.getElementById('login-modal');
  const formLogin = document.getElementById('form-login');
  const formCad = document.getElementById('form-cadastro');
  const titulo = document.getElementById('login-titulo');
  const toggle = document.getElementById('toggle-cadastro');
  document.getElementById('fechar-login').onclick = () => modal.classList.add('hidden');
  let mostrandoCad = false;
  toggle.addEventListener('click', (e) => {
    e.preventDefault();
    mostrandoCad = !mostrandoCad;
    formLogin.classList.toggle('hidden', mostrandoCad);
    formCad.classList.toggle('hidden', !mostrandoCad);
    titulo.textContent = mostrandoCad ? 'Cadastrar' : 'Entrar';
    toggle.textContent = mostrandoCad ? 'Ja tem conta? Entrar' : 'Nao tem conta? Cadastre-se';
  });
  formLogin.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const data = await apiFetch('/auth/login', { method: 'POST', body: { email: document.getElementById('login-email').value, senha: document.getElementById('login-senha').value } });
      setToken(data.token); if (data.refresh_token) setRefreshToken(data.refresh_token); setUsuario(data.user);
      modal.classList.add('hidden');
      configurarHeader();
      toast('Bem-vindo, ' + data.user.nome.split(' ')[0] + '!');
    } catch (e) { toast(e.message, 'erro'); }
  });
  formCad.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const data = await apiFetch('/auth/register', { method: 'POST', body: {
        nome: document.getElementById('cad-nome').value,
        email: document.getElementById('cad-email').value,
        telefone: document.getElementById('cad-telefone').value,
        senha: document.getElementById('cad-senha').value
      }});
      setToken(data.token); if (data.refresh_token) setRefreshToken(data.refresh_token); setUsuario(data.user);
      modal.classList.add('hidden');
      configurarHeader();
      toast('Cadastro feito!');
    } catch (e) { toast(e.message, 'erro'); }
  });
}

document.addEventListener('DOMContentLoaded', () => {
  carregarPromo();
  carregarSobre();
  mostrarTempoInfo();
  configurarHeader();
  configurarCarrinho();
  configurarLogin();
  carregarMaisPedidos();
  carregarCategorias();
  carregarProdutos();
  const busca = document.getElementById('busca');
  if (busca) {
    let t;
    busca.addEventListener('input', () => { clearTimeout(t); t = setTimeout(() => { buscaAtual = busca.value.trim(); carregarProdutos(); }, 300); });
  }
  if (new URLSearchParams(location.search).get('login') === '1') {
    document.getElementById('login-modal').classList.remove('hidden');
  }
});
async function carregarPromo() {
  try {
    const cfg = await getConfig();
    if (cfg.promo_ativo !== '1') return;
    const banner = document.getElementById('promo-banner');
    const inner = document.getElementById('promo-inner');
    if (!banner || !inner) return;
    document.getElementById('promo-titulo').textContent = cfg.promo_titulo || 'Promocao do dia';
    document.getElementById('promo-subtitulo').textContent = cfg.promo_subtitulo || '';
    if (cfg.promo_cor && cfg.promo_cor !== 'primaria') {
      inner.classList.add('cor-' + cfg.promo_cor);
    }
    banner.classList.remove('hidden');
  } catch {}
}

async function carregarSobre() {
  try {
    const cfg = await getConfig();
    if (cfg.sobre_ativo !== '1') return;
    const section = document.getElementById('sobre');
    if (!section) return;
    document.getElementById('sobre-titulo-h').textContent = cfg.sobre_titulo || 'Sobre a Doce Gula';
    document.getElementById('sobre-texto-p').textContent = cfg.sobre_texto || '';
    section.classList.remove('hidden');
  } catch {}
}