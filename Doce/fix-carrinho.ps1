# fix-carrinho.ps1 - Corrige o carrinho com event delegation
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$conteudo = @'
const carrinho = {
  _chave: 'carrinho',
  itens() { try { return JSON.parse(localStorage.getItem(this._chave) || '[]'); } catch { return []; } },
  salvar(itens) { localStorage.setItem(this._chave, JSON.stringify(itens)); this.atualizarUI(); },
  adicionar(produto, qtd) {
    qtd = qtd || 1;
    const itens = this.itens();
    const idx = itens.findIndex(i => i.produto_id === produto.id);
    if (idx >= 0) itens[idx].quantidade += qtd;
    else itens.push({ produto_id: produto.id, nome: produto.nome, preco: produto.preco, imagem_url: produto.imagem_url, quantidade: qtd, observacao: '' });
    this.salvar(itens);
  },
  remover(id) { this.salvar(this.itens().filter(i => i.produto_id !== id)); },
  alterarQtd(id, qtd) {
    if (qtd <= 0) return this.remover(id);
    const itens = this.itens();
    const it = itens.find(i => i.produto_id === id);
    if (it) { it.quantidade = qtd; this.salvar(itens); }
  },
  total() { return this.itens().reduce((a, i) => a + i.preco * i.quantidade, 0); },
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
      container.innerHTML = '<p class="carrinho-vazio">Seu carrinho ta vazio</p>';
      return;
    }
    container.innerHTML = itens.map(item => `
      <div class="item-carrinho" data-id="${item.produto_id}">
        <div class="item-info">
          <strong>${item.nome}</strong>
          <p>R$ ${item.preco.toFixed(2).replace('.', ',')}</p>
          <div class="qtd-controle">
            <button type="button" data-action="menos" data-id="${item.produto_id}">-</button>
            <span>${item.quantidade}</span>
            <button type="button" data-action="mais" data-id="${item.produto_id}">+</button>
          </div>
        </div>
        <div class="item-total">
          <strong>R$ ${(item.preco * item.quantidade).toFixed(2).replace('.', ',')}</strong>
          <button type="button" class="btn-remover" data-action="remover" data-id="${item.produto_id}">Remover</button>
        </div>
      </div>
    `).join('');

    if (!container._delegado) {
      container.addEventListener('click', (e) => {
        const btn = e.target.closest('button[data-action]');
        if (!btn) return;
        const action = btn.dataset.action;
        const id = Number(btn.dataset.id);
        if (action === 'menos') {
          const item = this.itens().find(i => i.produto_id === id);
          if (item) this.alterarQtd(id, item.quantidade - 1);
        } else if (action === 'mais') {
          const item = this.itens().find(i => i.produto_id === id);
          if (item) this.alterarQtd(id, item.quantidade + 1);
        } else if (action === 'remover') {
          this.remover(id);
        }
      });
      container._delegado = true;
    }
  }
};

window.carrinho = carrinho;
'@

$path = Join-Path (Get-Location) "public\js\carrinho.js"
[System.IO.File]::WriteAllText($path, $conteudo, $utf8)
Write-Host "OK  public/js/carrinho.js atualizado" -ForegroundColor Green