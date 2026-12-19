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
        '<strong>' + esc(item.nome) + '</strong>' +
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
        '<div class="sugestao-nome">' + esc(p.nome) + '</div>' +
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