let cupons = [];

async function carregar() {
  try {
    const data = await adminFetch('/cupons');
    cupons = data.cupons;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-cupons');
  if (cupons.length === 0) { tbody.innerHTML = '<tr><td colspan="8" class="vazio">Nenhum cupom. Crie o primeiro!</td></tr>'; return; }
  tbody.innerHTML = cupons.map(c => {
    const valor = c.tipo === 'percentual' ? c.valor + '%' : fmtPreco(c.valor);
    const usos = c.usos_maximos !== null ? c.usos_atuais + '/' + c.usos_maximos : c.usos_atuais + '/infinito';
    const validade = c.validade ? new Date(c.validade).toLocaleDateString('pt-BR') : 'sem validade';
    return '<tr>' +
      '<td><strong>' + c.codigo + '</strong></td>' +
      '<td>' + (c.tipo === 'percentual' ? 'Percentual' : 'Fixo') + '</td>' +
      '<td><strong>' + valor + '</strong></td>' +
      '<td>' + fmtPreco(c.minimo_compra) + '</td>' +
      '<td>' + validade + '</td>' +
      '<td>' + usos + '</td>' +
      '<td><span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (c.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
      '<td><div class="acoes">' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + c.id + '" type="button">Editar</button>' +
      '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + c.id + '" type="button">' + (c.ativo ? 'Desativar' : 'Ativar') + '</button>' +
      '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + c.id + '" type="button">Excluir</button>' +
      '</div></td></tr>';
  }).join('');

  tbody.querySelectorAll('[data-editar]').forEach(btn => btn.addEventListener('click', () => editar(Number(btn.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(btn => btn.addEventListener('click', () => toggle(Number(btn.dataset.toggle), btn)));
  tbody.querySelectorAll('[data-deletar]').forEach(btn => btn.addEventListener('click', () => deletar(Number(btn.dataset.deletar), btn)));
}

function abrirForm(c) {
  if (c) {
    document.getElementById('form-titulo').textContent = 'Editar cupom';
    document.getElementById('form-id').value = c.id;
    document.getElementById('form-codigo').value = c.codigo;
    document.getElementById('form-tipo').value = c.tipo;
    document.getElementById('form-valor').value = c.valor;
    document.getElementById('form-minimo').value = c.minimo_compra;
    document.getElementById('form-max').value = c.usos_maximos || '';
    document.getElementById('form-validade').value = c.validade ? new Date(c.validade).toISOString().slice(0, 16) : '';
  } else {
    document.getElementById('form-titulo').textContent = 'Novo cupom';
    document.getElementById('form-cupom').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-minimo').value = 0;
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }
function editar(id) { const c = cupons.find(x => x.id === id); if (c) abrirForm(c); }

async function toggle(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/cupons/' + id + '/ativo', { method: 'PATCH' });
    toast('Alterado');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir este cupom?')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/cupons/' + id, { method: 'DELETE' });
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
  renderSidebar('cupons');
  document.getElementById('form-cupom').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      codigo: document.getElementById('form-codigo').value.trim(),
      tipo: document.getElementById('form-tipo').value,
      valor: Number(document.getElementById('form-valor').value),
      minimo_compra: Number(document.getElementById('form-minimo').value) || 0,
      usos_maximos: document.getElementById('form-max').value ? Number(document.getElementById('form-max').value) : null,
      validade: document.getElementById('form-validade').value || null
    };
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) { await adminFetch('/cupons/' + id, { method: 'PUT', body }); toast('Cupom atualizado'); }
      else { await adminFetch('/cupons', { method: 'POST', body }); toast('Cupom criado'); }
      fecharForm();
      await carregar();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });
  carregar();
});