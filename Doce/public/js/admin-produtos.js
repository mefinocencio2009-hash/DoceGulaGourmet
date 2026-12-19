let categorias = [];
let produtos = [];
let paginaAtual = 1;
let totalPaginas = 1;

async function carregarTudo() {
  try {
    const [cats, prods] = await Promise.all([
      adminFetch('/categorias/todas'),
      adminFetch('/produtos/admin/todos?pagina=' + paginaAtual + '&por_pagina=20')
    ]);
    categorias = cats.categorias;
    produtos = prods.produtos;
    totalPaginas = prods.total_paginas;
    renderTabela();
    renderPaginacao(prods.total);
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

function renderPaginacao(total) {
  const cont = document.getElementById('paginacao');
  if (!cont) return;
  if (totalPaginas <= 1) { cont.innerHTML = ''; return; }
  cont.innerHTML =
    '<span class="pag-info">' + total + ' produto' + (total !== 1 ? 's' : '') + '</span>' +
    '<div class="pag-botoes">' +
    (paginaAtual > 1 ? '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="irParaPagina(' + (paginaAtual - 1) + ')" type="button">Anterior</button>' : '') +
    '<span class="pag-atual">Pagina ' + paginaAtual + ' de ' + totalPaginas + '</span>' +
    (paginaAtual < totalPaginas ? '<button class="btn-admin btn-admin-sec btn-admin-sm" onclick="irParaPagina(' + (paginaAtual + 1) + ')" type="button">Proxima</button>' : '') +
    '</div>';
}

function irParaPagina(p) {
  paginaAtual = p;
  carregarTudo();
  window.scrollTo({ top: 0, behavior: 'smooth' });
}
window.irParaPagina = irParaPagina;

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
        fecharFormulario();
        await carregarTudo();
      } else {
        const created = await adminFetch('/produtos', { method: 'POST', body: form });
        document.getElementById('form-id').value = created.produto.id;
        document.getElementById('form-titulo').textContent = 'Editar produto';
        toast('Produto criado! Agora adicione adicionais abaixo se quiser.');
        await carregarAddonsAdmin(created.produto.id);
        await carregarTudo();
      }
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });

  const addonBtn = document.getElementById('addon-new-btn');
  if (addonBtn) {
    addonBtn.addEventListener('click', async () => {
      const pid = document.getElementById('form-id').value;
      const nome = document.getElementById('addon-new-nome').value.trim();
      const preco = document.getElementById('addon-new-preco').value;
      if (!pid) return toast('Salve o produto primeiro', 'erro');
      if (!nome) return toast('Nome do adicional obrigatorio', 'erro');
      if (preco === '' || isNaN(Number(preco))) return toast('Preco invalido', 'erro');
      try {
        await adicionarAddon(pid, nome, preco);
        document.getElementById('addon-new-nome').value = '';
        document.getElementById('addon-new-preco').value = '';
        await carregarAddonsAdmin(pid);
        toast('Adicional adicionado');
      } catch (e) { toast(e.message, 'erro'); }
    });
  }

  document.getElementById('form-imagem').addEventListener('change', (e) => {
    const file = e.target.files[0];
    if (!file) { document.getElementById('preview-imagem').style.display = 'none'; return; }
    const url = URL.createObjectURL(file);
    document.getElementById('preview-img').src = url;
    document.getElementById('preview-imagem').style.display = '';
  });

  carregarTudo();
});
async function carregarAddonsAdmin(produtoId) {
  const section = document.getElementById('addons-section');
  const list = document.getElementById('addons-list');
  if (!section || !list) return;
  if (!produtoId) { section.classList.add('hidden'); list.innerHTML = ''; return; }
  section.classList.remove('hidden');
  try {
    const data = await adminFetch('/produtos/' + produtoId + '/addons/admin');
    const addons = data.addons || [];
    if (addons.length === 0) {
      list.innerHTML = '<p style="font-size:.82rem;color:#6E6E73;margin-bottom:.5rem">Nenhum adicional cadastrado ainda.</p>';
      return;
    }
    list.innerHTML = addons.map(a =>
      '<div class="addon-item-admin ' + (a.ativo ? '' : 'inativo') + '" data-addon-id="' + a.id + '">' +
      '<span class="nome">' + a.nome + '</span>' +
      '<span class="preco">R$ ' + Number(a.preco).toFixed(2).replace('.', ',') + '</span>' +
      '<button type="button" class="btn-mini" data-addon-toggle="' + a.id + '">' + (a.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button type="button" class="btn-mini btn-mini-danger" data-addon-delete="' + a.id + '">Excluir</button>' +
      '</div>'
    ).join('');
    list.querySelectorAll('[data-addon-toggle]').forEach(btn => btn.addEventListener('click', async () => {
      try {
        await adminFetch('/addons/' + btn.dataset.addonToggle + '/ativo', { method: 'PATCH' });
        await carregarAddonsAdmin(produtoId);
      } catch (e) { toast(e.message, 'erro'); }
    }));
    list.querySelectorAll('[data-addon-delete]').forEach(btn => btn.addEventListener('click', async () => {
      if (!confirm('Excluir este adicional?')) return;
      try {
        await adminFetch('/addons/' + btn.dataset.addonDelete, { method: 'DELETE' });
        toast('Adicional removido');
        await carregarAddonsAdmin(produtoId);
      } catch (e) { toast(e.message, 'erro'); }
    }));
  } catch (e) {
    list.innerHTML = '<p style="font-size:.82rem;color:#D64545">' + e.message + '</p>';
  }
}

async function adicionarAddon(produtoId, nome, preco) {
  await adminFetch('/produtos/' + produtoId + '/addons', {
    method: 'POST',
    body: { nome, preco: Number(preco) }
  });
}