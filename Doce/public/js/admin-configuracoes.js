document.addEventListener('DOMContentLoaded', async () => {
  if (!guardAdmin()) return;
  renderSidebar('config');

  const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_titulo', 'sobre_texto'];
  const checkboxes = ['promo_ativo', 'sobre_ativo'];

  try {
    const data = await adminFetch('/config');
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el && data[k] !== undefined && data[k] !== null) el.value = data[k];
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) el.checked = String(data[k]) === '1';
    }
  } catch (err) {
    toast(err.message, 'erro');
  }

  const form = document.getElementById('form-config');
  if (!form) return;

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const body = {};
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el) body[k] = el.value;
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) body[k] = el.checked ? '1' : '0';
    }
    const btn = form.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      await adminFetch('/config', { method: 'PUT', body });
      toast('Configura\u00e7\u00f5es salvas');
    } catch (err) {
      toast(err.message, 'erro');
    }
    setLoading(btn, false);
  });
});