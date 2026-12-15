document.addEventListener('DOMContentLoaded', () => {
  const user = getUsuario();
  if (user && user.role === 'admin') { location.href = '/admin/'; return; }

  document.getElementById('form-login').addEventListener('submit', async (e) => {
    e.preventDefault();
    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Entrando...';
    try {
      const data = await adminFetch('/auth/login', {
        method: 'POST',
        body: { email: document.getElementById('email').value, senha: document.getElementById('senha').value }
      });
      if (data.user.role !== 'admin') throw new Error('Esta conta nao e de administrador');
      localStorage.setItem('token', data.token);
      if (data.refresh_token) localStorage.setItem('refresh_token', data.refresh_token);
      localStorage.setItem('usuario', JSON.stringify(data.user));
      location.href = '/admin/';
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Entrar';
    }
  });
});