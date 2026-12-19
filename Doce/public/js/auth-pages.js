document.addEventListener('DOMContentLoaded', () => {
  // Pagina: verificar-email.html
  const verificarForm = document.getElementById('titulo');
  if (verificarForm && location.pathname.endsWith('verificar-email.html')) {
    verificarEmail();
  }

  // Pagina: esqueci-senha.html
  const formEsqueci = document.getElementById('form-esqueci');
  if (formEsqueci) {
    formEsqueci.addEventListener('submit', async (e) => {
      e.preventDefault();
      const btn = document.getElementById('btn-enviar');
      btn.disabled = true; btn.textContent = 'Enviando...';
      try {
        const email = document.getElementById('email').value.trim();
        const data = await apiFetch('/auth/esqueci-senha', { method: 'POST', body: { email } });
        document.getElementById('sucesso').classList.remove('hidden');
        formEsqueci.style.display = 'none';
        if (data.debug_reset_token) {
          const dbg = document.getElementById('debug');
          dbg.classList.remove('hidden');
          dbg.innerHTML = '<strong>DEV:</strong> link de reset: <a href="/resetar-senha.html?token=' + data.debug_reset_token + '" style="color:#C9184A">clique aqui</a>';
        }
      } catch (err) {
        toast(err.message, 'erro');
        btn.disabled = false; btn.textContent = 'Enviar link';
      }
    });
  }

  // Pagina: resetar-senha.html
  const formReset = document.getElementById('form-reset');
  if (formReset) {
    const token = new URLSearchParams(location.search).get('token');
    if (!token) {
      document.querySelector('.auth-card').innerHTML = '<h1>Link invalido</h1><p>Falta o token na URL. Solicite um novo link em <a href="/esqueci-senha.html">esqueci minha senha</a>.</p>';
      return;
    }
    formReset.addEventListener('submit', async (e) => {
      e.preventDefault();
      const senha_nova = document.getElementById('senha-nova').value;
      const conf = document.getElementById('senha-conf').value;
      if (senha_nova !== conf) return toast('Senhas nao coincidem', 'erro');
      if (senha_nova.length < 8) return toast('Senha deve ter no minimo 8 caracteres', 'erro');
      const btn = document.getElementById('btn-salvar');
      btn.disabled = true; btn.textContent = 'Salvando...';
      try {
        await apiFetch('/auth/resetar-senha', { method: 'POST', body: { token, senha_nova } });
        document.getElementById('sucesso').classList.remove('hidden');
        formReset.style.display = 'none';
      } catch (err) {
        toast(err.message, 'erro');
        btn.disabled = false; btn.textContent = 'Salvar nova senha';
      }
    });
  }
});

async function verificarEmail() {
  const token = new URLSearchParams(location.search).get('token');
  const spinner = document.getElementById('spinner');
  const icone = document.getElementById('icone');
  const titulo = document.getElementById('titulo');
  const msg = document.getElementById('mensagem');
  const btnVoltar = document.getElementById('btn-voltar');

  if (!token) {
    spinner.classList.add('hidden');
    icone.textContent = '!';
    icone.classList.remove('hidden');
    titulo.textContent = 'Link invalido';
    msg.textContent = 'O link de verificacao nao contem token. Use o link enviado no email.';
    btnVoltar.classList.remove('hidden');
    return;
  }

  try {
    await apiFetch('/auth/verificar-email', { method: 'POST', body: { token } });
    try {
      if (getUsuario()) {
        const me = await apiFetch('/auth/me');
        if (me && me.user) setUsuario(me.user);
      }
    } catch (e) {}
    spinner.classList.add('hidden');
    icone.textContent = 'OK';
    icone.classList.remove('hidden');
    icone.style.color = '#2FA36B';
    icone.style.fontWeight = '900';
    titulo.textContent = 'Email confirmado!';
    msg.textContent = 'Tudo certo. Agora voce pode fazer pedidos e receber promocoes.';
    btnVoltar.classList.remove('hidden');
  } catch (err) {
    spinner.classList.add('hidden');
    icone.textContent = 'X';
    icone.classList.remove('hidden');
    icone.style.color = '#D64545';
    icone.style.fontWeight = '900';
    titulo.textContent = 'Nao foi possivel confirmar';
    msg.textContent = err.message;
    btnVoltar.classList.remove('hidden');
  }
}