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