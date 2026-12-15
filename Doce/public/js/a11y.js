// Acessibilidade global — Doce Gula
(function() {
  // ---------- aria-live em toasts ----------
  // Envolve a funcao global toast pra garantir que o elemento tenha role e aria-live
  const origToast = window.toast;
  window.toast = function(mensagem, tipo) {
    let el = document.getElementById('toast');
    if (!el) {
      el = document.createElement('div');
      el.id = 'toast';
      el.className = 'toast hidden';
      document.body.appendChild(el);
    }
    el.setAttribute('role', 'status');
    el.setAttribute('aria-live', 'polite');
    el.setAttribute('aria-atomic', 'true');
    if (origToast) return origToast(mensagem, tipo);
    el.textContent = mensagem;
    el.className = 'toast ' + (tipo || 'sucesso');
    setTimeout(() => { el.className = 'toast hidden'; }, 3000);
  };

  // ---------- Focus trap em modais ----------
  // Quando um .modal-overlay perde a classe .hidden, foca o primeiro campo
  // e impede que Tab saia do modal. ESC fecha.
  let modalAtivo = null;
  let ultimoFoco = null;

  function focarPrimeiro(modal) {
    const focaveis = modal.querySelectorAll('input, button, select, textarea, a[href]');
    for (const el of focaveis) {
      if (!el.disabled && el.offsetParent !== null && !el.classList.contains('btn-fechar')) {
        el.focus();
        return;
      }
    }
    const closeBtn = modal.querySelector('.btn-fechar');
    if (closeBtn) closeBtn.focus();
  }

  function prenderTab(e) {
    if (!modalAtivo || e.key !== 'Tab') return;
    const focaveis = modalAtivo.querySelectorAll('input, button, select, textarea, a[href]');
    const visiveis = Array.from(focaveis).filter(el => !el.disabled && el.offsetParent !== null);
    if (visiveis.length === 0) return;
    const primeiro = visiveis[0];
    const ultimo = visiveis[visiveis.length - 1];
    if (e.shiftKey && document.activeElement === primeiro) {
      e.preventDefault();
      ultimo.focus();
    } else if (!e.shiftKey && document.activeElement === ultimo) {
      e.preventDefault();
      primeiro.focus();
    }
  }

  // Observa mudancas de classe em modais
  const observer = new MutationObserver((muts) => {
    for (const m of muts) {
      if (!m.target.classList.contains('modal-overlay')) continue;
      const modal = m.target;
      if (!modal.classList.contains('hidden') && !modalAtivo) {
        modalAtivo = modal;
        ultimoFoco = document.activeElement;
        modal.setAttribute('role', 'dialog');
        modal.setAttribute('aria-modal', 'true');
        setTimeout(() => focarPrimeiro(modal), 50);
      } else if (modal.classList.contains('hidden') && modalAtivo === modal) {
        modalAtivo = null;
        if (ultimoFoco && ultimoFoco.focus) ultimoFoco.focus();
      }
    }
  });

  document.addEventListener('DOMContentLoaded', () => {
    document.querySelectorAll('.modal-overlay').forEach(el => {
      observer.observe(el, { attributes: true, attributeFilter: ['class'] });
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && modalAtivo) {
        modalAtivo.classList.add('hidden');
      }
      prenderTab(e);
    });
  });
})();