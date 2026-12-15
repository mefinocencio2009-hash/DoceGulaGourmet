let zonas = [];

async function carregar() {
  try {
    const data = await adminFetch('/entregas/admin/todas');
    zonas = data.bairros;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-bairros');
  if (zonas.length === 0) {
    tbody.innerHTML = '<tr><td colspan="5" class="vazio">Nenhum bairro cadastrado. Clique em "+ Novo bairro" para comecar.</td></tr>';
    return;
  }
  tbody.innerHTML = zonas.map(z => (
    '<tr>' +
    '<td><strong>' + z.bairro + '</strong></td>' +
    '<td>' + fmtPreco(z.taxa) + '</td>' +
    '<td>' + (z.tempo_extra_min > 0 ? '+' + z.tempo_extra_min + ' min' : '-') + '</td>' +
    '<td><span class="badge-status ' + (z.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (z.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
    '<td><div class="acoes">' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + z.id + '" type="button">Editar</button>' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + z.id + '" type="button">' + (z.ativo ? 'Desativar' : 'Ativar') + '</button>' +
    '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + z.id + '" type="button">Excluir</button>' +
    '</div></td></tr>'
  )).join('');

  tbody.querySelectorAll('[data-editar]').forEach(b => b.addEventListener('click', () => editar(Number(b.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(b => b.addEventListener('click', () => toggle(Number(b.dataset.toggle), b)));
  tbody.querySelectorAll('[data-deletar]').forEach(b => b.addEventListener('click', () => deletar(Number(b.dataset.deletar), b)));
}

function abrirForm(z) {
  if (z) {
    document.getElementById('form-titulo').textContent = 'Editar bairro';
    document.getElementById('form-id').value = z.id;
    document.getElementById('form-bairro-nome').value = z.bairro;
    document.getElementById('form-taxa').value = z.taxa;
    document.getElementById('form-tempo').value = z.tempo_extra_min;
  } else {
    document.getElementById('form-titulo').textContent = 'Novo bairro';
    document.getElementById('form-bairro').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-tempo').value = 0;
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }
function editar(id) { const z = zonas.find(x => x.id === id); if (z) abrirForm(z); }

async function toggle(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/entregas/' + id + '/ativo', { method: 'PATCH' });
    toast('Alterado');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir este bairro?')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/entregas/' + id, { method: 'DELETE' });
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
  renderSidebar('entregas');

  document.getElementById('form-bairro').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      bairro: document.getElementById('form-bairro-nome').value.trim(),
      taxa: Number(document.getElementById('form-taxa').value),
      tempo_extra_min: Number(document.getElementById('form-tempo').value) || 0
    };
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) { await adminFetch('/entregas/' + id, { method: 'PUT', body }); toast('Bairro atualizado'); }
      else { await adminFetch('/entregas', { method: 'POST', body }); toast('Bairro criado'); }
      fecharForm();
      await carregar();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });

  carregar();
});