(function() {
  document.addEventListener('DOMContentLoaded', async () => {
    const u = getUsuario();
    if (!u) return;
    if (u.email_verificado === true) return;

    const cart = JSON.parse(localStorage.getItem('carrinho') || '[]');
    if (cart.length === 0) return;

    const grid = document.querySelector('.checkout-grid');
    const steps = document.querySelector('.checkout-steps');
    const gate = document.getElementById('email-gate');
    if (!gate) return;

    function showGate() {
      if (grid) grid.style.display = 'none';
      if (steps) steps.style.display = 'none';
      gate.classList.remove('hidden');
    }
    function hideGate() {
      if (grid) grid.style.display = '';
      if (steps) steps.style.display = '';
      gate.classList.add('hidden');
    }

    showGate();

    try {
      const me = await apiFetch('/auth/me');
      if (me && me.user && me.user.email_verificado) {
        setUsuario(me.user);
        hideGate();
        return;
      }
    } catch (e) {}

    const btn = document.getElementById('btn-gate-reenviar');
    if (btn) {
      btn.addEventListener('click', async () => {
        btn.disabled = true; btn.textContent = 'Enviando...';
        try {
          const r = await apiFetch('/auth/reenviar-verificacao', { method: 'POST' });
          if (r.debug_token) {
            const dbg = document.getElementById('email-gate-debug');
            if (dbg) {
              dbg.classList.remove('hidden');
              dbg.innerHTML = '<strong>DEV:</strong> link de confirma\u00e7\u00e3o: <a href="/verificar-email.html?token=' + encodeURIComponent(r.debug_token) + '">Clique aqui</a>';
            }
          }
          btn.textContent = 'E-mail reenviado!';
        } catch (e) {
          btn.disabled = false; btn.textContent = 'Reenviar e-mail de confirma\u00e7\u00e3o';
          if (typeof toast === 'function') toast(e.message, 'erro');
        }
      });
    }
  });
})();