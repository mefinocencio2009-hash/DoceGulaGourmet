document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('conta');

  const user = getUsuario();
  document.getElementById('perfil-info').innerHTML =
    '<p style="margin-bottom:.5rem"><strong>Nome:</strong> ' + user.nome + '</p>' +
    '<p style="margin-bottom:.5rem"><strong>Email:</strong> ' + user.email + '</p>' +
    '<p><strong>Tipo:</strong> ' + (user.role === 'admin' ? 'Administrador' : 'Cliente') + '</p>';

  document.getElementById('form-senha').addEventListener('submit', async (e) => {
    e.preventDefault();
    const atual = document.getElementById('senha-atual').value;
    const nova = document.getElementById('senha-nova').value;
    const conf = document.getElementById('senha-conf').value;

    if (nova !== conf) return toast('Nova senha e confirmacao nao coincidem', 'erro');
    if (nova.length < 8) return toast('Nova senha deve ter no minimo 8 caracteres', 'erro');
    if (atual === nova) return toast('Nova senha deve ser diferente da atual', 'erro');

    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Alterando...';
    try {
      await adminFetch('/auth/senha', { method: 'PATCH', body: { senha_atual: atual, senha_nova: nova } });
      toast('Senha alterada! Faca login novamente.');
      setTimeout(() => { logout(); }, 1500);
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Alterar senha';
    }
  });
});
document.addEventListener('DOMContentLoaded', () => {
  const formEmail = document.getElementById('form-email');
  if (!formEmail) return;
  formEmail.addEventListener('submit', async (e) => {
    e.preventDefault();
    const email_novo = document.getElementById('email-novo').value.trim();
    const senha_atual = document.getElementById('email-senha').value;
    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Alterando...';
    try {
      await adminFetch('/auth/email', { method: 'PATCH', body: { email_novo, senha_atual } });
      toast('E-mail alterado! Fa\u00e7a login novamente.');
      setTimeout(() => { logout(); }, 1500);
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Alterar e-mail';
    }
  });
});