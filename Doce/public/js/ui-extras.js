
function renderSkeletonCards(n) {
  n = n || 6;
  let html = '';
  for (let i = 0; i < n; i++) {
    html += '<div class="skeleton-card">' +
      '<div class="skeleton-img"></div>' +
      '<div class="skeleton-body">' +
      '<div class="skeleton-line title"></div>' +
      '<div class="skeleton-line desc"></div>' +
      '<div class="skeleton-line desc short"></div>' +
      '<div class="skeleton-footer">' +
      '<div class="skeleton-line price"></div>' +
      '<div class="skeleton-line btn"></div>' +
      '</div></div></div>';
  }
  return html;
}

function renderSkeletonRows(n) {
  n = n || 3;
  let html = '';
  for (let i = 0; i < n; i++) {
    html += '<div class="skeleton-row"><div class="skeleton-line"></div><div class="skeleton-line"></div><div class="skeleton-line"></div></div>';
  }
  return html;
}

const EMPTY_SVGS = {
  carrinho: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><path d="M30 45 h40 l-5 15 h-30 z" fill="none" stroke="#C9184A" stroke-width="2.5" stroke-linejoin="round"/><circle cx="38" cy="67" r="3" fill="#C9184A"/><circle cx="62" cy="67" r="3" fill="#C9184A"/></svg>',
  pedidos: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><rect x="35" y="28" width="30" height="44" rx="3" fill="none" stroke="#C9184A" stroke-width="2.5"/><path d="M42 40 h16 M42 50 h16 M42 60 h10" stroke="#C9184A" stroke-width="2" stroke-linecap="round"/></svg>',
  busca: '<svg class="empty-svg" viewBox="0 0 100 100" fill="none" aria-hidden="true"><circle cx="50" cy="50" r="45" fill="#FFF7EF" stroke="#FFC43D" stroke-width="2" stroke-dasharray="4 4"/><circle cx="45" cy="45" r="15" fill="none" stroke="#C9184A" stroke-width="2.5"/><path d="M55 55 L65 65" stroke="#C9184A" stroke-width="2.5" stroke-linecap="round"/></svg>'
};

function renderEmptyState(tipo, opts) {
  opts = opts || {};
  const svg = EMPTY_SVGS[tipo] || EMPTY_SVGS.busca;
  const titulo = opts.titulo || 'Nada por aqui';
  const desc = opts.desc || '';
  const cta = opts.cta || '';
  return '<div class="empty-state">' + svg +
    '<p class="empty-title">' + titulo + '</p>' +
    (desc ? '<p class="empty-desc">' + desc + '</p>' : '') +
    cta + '</div>';
}

const produtosCache = {};
function cacheProdutos(lista) {
  if (!Array.isArray(lista)) return;
  for (const p of lista) produtosCache[p.id] = p;
}

function renderProdutoCard(p) {
  const img = p.imagem_url ? 'style="background-image:url(\'' + p.imagem_url + '\')"' : '';
  const placeholder = p.imagem_url ? '' : '<span class="produto-img-placeholder">DG</span>';
  const btn = p.estoque > 0
    ? '<button class="btn btn-primario btn-sm" data-add="' + p.id + '" type="button">+ Adicionar</button>'
    : '<span class="esgotado">Esgotado</span>';
  let badges = '';
  if (p.badge_top) badges += '<span class="produto-badge top">\u2605 Mais pedido</span>';
  else if (p.badge_novo) badges += '<span class="produto-badge novo">\u2728 Novo</span>';
  return '<div class="produto-card" data-produto-id="' + p.id + '">' +
    '<div class="produto-img" ' + img + '>' + badges + placeholder + '</div>' +
    '<div class="produto-body">' +
    '<h3>' + esc(p.nome) + '</h3>' +
    '<p class="produto-desc">' + esc(p.descricao || '') + '</p>' +
    '<div class="produto-footer">' +
    '<strong class="produto-preco">R$ ' + Number(p.preco).toFixed(2).replace('.', ',') + '</strong>' +
    btn + '</div></div></div>';
}

function bindProdutoCards(container) {
  if (!container) return;
  container.onclick = function(e) {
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
    const card = e.target.closest('.produto-card');
    if (card) {
      const id = Number(card.dataset.produtoId);
      const prod = produtosCache[id];
      if (prod) abrirProdutoModal(prod);
    }
  };
}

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
      '<span class="pm-addon-nome">' + esc(a.nome) + '</span>' +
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
function flyToCartFrom(sourceEl, imgUrl) {
  if (window.innerWidth < 640) return;
  const cart = document.getElementById('btn-carrinho');
  if (!cart || !sourceEl) return;
  const rect = sourceEl.getBoundingClientRect();
  const cartRect = cart.getBoundingClientRect();
  const fly = document.createElement('div');
  fly.style.cssText = 'position:fixed;left:' + rect.left + 'px;top:' + rect.top + 'px;width:' + rect.width + 'px;height:' + rect.height + 'px;background:' + (imgUrl ? 'url(' + imgUrl + ') center/cover' : 'linear-gradient(135deg,#FFE4C4,#FFC9D9)') + ';border-radius:12px;z-index:9999;pointer-events:none;transition:all .65s cubic-bezier(.4,0,.2,1);box-shadow:0 4px 16px rgba(0,0,0,.2)';
  document.body.appendChild(fly);
  requestAnimationFrame(function() {
    fly.style.left = (cartRect.left + cartRect.width / 2 - 10) + 'px';
    fly.style.top = (cartRect.top + cartRect.height / 2 - 10) + 'px';
    fly.style.width = '20px';
    fly.style.height = '20px';
    fly.style.opacity = '0';
    fly.style.borderRadius = '50%';
  });
  setTimeout(function() { fly.remove(); }, 700);
}

function bounceCounter() {
  const c = document.getElementById('carrinho-contador');
  if (!c) return;
  c.classList.remove('bounce');
  void c.offsetWidth;
  c.classList.add('bounce');
  setTimeout(function() { c.classList.remove('bounce'); }, 450);
}

function dispararConfetti() {
  if (typeof confetti === 'undefined') return false;
  confetti({
    particleCount: 100,
    spread: 70,
    origin: { y: 0.6 },
    colors: ['#C9184A', '#E8892F', '#FFC43D', '#FFF7EF']
  });
  return true;
}

window.renderSkeletonCards = renderSkeletonCards;
window.renderSkeletonRows = renderSkeletonRows;
window.renderEmptyState = renderEmptyState;
window.cacheProdutos = cacheProdutos;
window.renderProdutoCard = renderProdutoCard;
window.bindProdutoCards = bindProdutoCards;
window.abrirProdutoModal = abrirProdutoModal;
window.fecharProdutoModal = fecharProdutoModal;
window.pmAumentar = pmAumentar;
window.pmDiminuir = pmDiminuir;
window.pmAdicionar = pmAdicionar;
window.flyToCartFrom = flyToCartFrom;
window.bounceCounter = bounceCounter;
window.dispararConfetti = dispararConfetti;