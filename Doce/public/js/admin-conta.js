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