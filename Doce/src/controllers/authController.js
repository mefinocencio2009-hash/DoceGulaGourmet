import { randomBytes } from 'node:crypto';
import db from '../config/db.js';
import { hashPassword, verifyPassword } from '../utils/password.js';
import { gerarAccessToken, gerarRefreshToken, verificarRefreshToken, revogarRefreshToken, revogarTodosDoUsuario } from '../utils/jwt.js';
import { enviarEmail, templateEmail } from '../utils/mailer.js';

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const APP_URL = process.env.APP_URL || 'http://localhost:3000';

function respostaAuth(user) {
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  const { token: refresh_token } = gerarRefreshToken(user.id);
  return {
    user: {
      id: user.id, nome: user.nome, email: user.email,
      telefone: user.telefone, role: user.role,
      email_verificado: user.email_verificado === 1 || user.email_verificado === true
    },
    token, refresh_token
  };
}

function gerarToken() { return randomBytes(32).toString('hex'); }

export async function registrar(req, res, next) {
  try {
    const { nome, email, telefone, senha } = req.body || {};
    if (!nome || !email || !senha) return res.status(400).json({ erro: 'Nome, email e senha sao obrigatorios' });
    if (!EMAIL_REGEX.test(email)) return res.status(400).json({ erro: 'Email invalido' });
    if (senha.length < 6) return res.status(400).json({ erro: 'Senha deve ter no minimo 6 caracteres' });

    const emailNorm = email.toLowerCase().trim();
    if (db.prepare('SELECT id FROM users WHERE email = ?').get(emailNorm)) {
      return res.status(409).json({ erro: 'Email ja cadastrado' });
    }

    const senha_hash = await hashPassword(senha);
    const email_token = gerarToken();

    const info = db.prepare(
      "INSERT INTO users (nome, email, telefone, senha_hash, role, email_verificado, email_token) " +
      "VALUES (?, ?, ?, ?, 'cliente', 0, ?)"
    ).run(nome.trim(), emailNorm, telefone || null, senha_hash, email_token);

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(info.lastInsertRowid);
    const resposta = respostaAuth(user);
    if (process.env.NODE_ENV !== 'production') resposta.debug_token = email_token;

    const url = APP_URL + '/verificar-email.html?token=' + email_token;
    enviarEmail({
      to: emailNorm,
      subject: 'Confirme seu email - Doce Gula',
      html: templateEmail({
        titulo: 'Ola, ' + nome.trim().split(' ')[0] + '!',
        mensagem: 'Falta pouco para voce comecar a pedir na Doce Gula. Confirme seu email clicando no botao abaixo.',
        botaoTexto: 'Confirmar meu email',
        botaoUrl: url
      })
    }).catch(err => console.error('Falha email verificacao:', err.message));

    return res.status(201).json(resposta);
  } catch (err) { next(err); }
}

export async function login(req, res, next) {
  try {
    const { email, senha } = req.body || {};
    if (!email || !senha) return res.status(400).json({ erro: 'Email e senha sao obrigatorios' });
    const user = db.prepare('SELECT * FROM users WHERE email = ?').get(email.toLowerCase().trim());
    if (!user) return res.status(401).json({ erro: 'Credenciais invalidas' });
    const ok = await verifyPassword(senha, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Credenciais invalidas' });
    return res.json(respostaAuth(user));
  } catch (err) { next(err); }
}

export function refresh(req, res) {
  const { refresh_token } = req.body || {};
  if (!refresh_token) return res.status(400).json({ erro: 'refresh_token obrigatorio' });
  const row = verificarRefreshToken(refresh_token);
  if (!row) return res.status(401).json({ erro: 'Refresh token invalido ou expirado' });
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(row.user_id);
  if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });

  // Rotate: revoke old, issue new (single-use refresh token)
  revogarRefreshToken(refresh_token);
  const { token: novo_refresh } = gerarRefreshToken(user.id);
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  return res.json({
    token,
    refresh_token: novo_refresh,
    user: {
      id: user.id, nome: user.nome, email: user.email,
      telefone: user.telefone, role: user.role,
      email_verificado: user.email_verificado === 1 || user.email_verificado === true
    }
  });
}

export function logout(req, res) {
  const { refresh_token } = req.body || {};
  if (refresh_token) revogarRefreshToken(refresh_token);
  res.json({ ok: true });
}

export function me(req, res) {
  const user = db.prepare('SELECT id, nome, email, telefone, role, criado_em, email_verificado FROM users WHERE id = ?').get(req.user.id);
  if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });
  user.email_verificado = user.email_verificado === 1 || user.email_verificado === true;
  return res.json({ user });
}

export async function trocarSenha(req, res, next) {
  try {
    const { senha_atual, senha_nova } = req.body || {};
    if (!senha_atual || !senha_nova) return res.status(400).json({ erro: 'Senha atual e nova sao obrigatorias' });
    if (senha_nova.length < 8) return res.status(400).json({ erro: 'Nova senha deve ter no minimo 8 caracteres' });
    if (senha_atual === senha_nova) return res.status(400).json({ erro: 'Nova senha deve ser diferente da atual' });

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });
    const ok = await verifyPassword(senha_atual, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Senha atual incorreta' });

    const novoHash = await hashPassword(senha_nova);
    db.prepare('UPDATE users SET senha_hash = ? WHERE id = ?').run(novoHash, user.id);
    revogarTodosDoUsuario(user.id);
    return res.json({ ok: true, mensagem: 'Senha alterada. Faca login novamente.' });
  } catch (err) { next(err); }
}

// NOVO: verificar email
export function verificarEmail(req, res) {
  const { token } = req.body || {};
  if (!token) return res.status(400).json({ erro: 'Token obrigatorio' });
  const user = db.prepare('SELECT * FROM users WHERE email_token = ?').get(token);
  if (!user) return res.status(400).json({ erro: 'Token invalido ou ja usado' });
  db.prepare('UPDATE users SET email_verificado = 1, email_token = NULL WHERE id = ?').run(user.id);
  return res.json({ ok: true, mensagem: 'Email confirmado com sucesso!' });
}

// NOVO: reenviar verificacao (precisa estar logado)
export function reenviarVerificacao(req, res) {
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id);
  if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });
  if (user.email_verificado === 1) return res.status(400).json({ erro: 'Email ja verificado' });

  const email_token = gerarToken();
  db.prepare('UPDATE users SET email_token = ? WHERE id = ?').run(email_token, user.id);

  const url = APP_URL + '/verificar-email.html?token=' + email_token;
  enviarEmail({
    to: user.email,
    subject: 'Confirme seu email - Doce Gula',
    html: templateEmail({
      titulo: 'Reenvio de confirmacao',
      mensagem: 'Aqui esta o link para confirmar seu email na Doce Gula.',
      botaoTexto: 'Confirmar meu email',
      botaoUrl: url
    })
  }).catch(err => console.error('Falha reenvio:', err.message));

  const resposta = { ok: true, mensagem: 'Email reenviado' };
  if (process.env.NODE_ENV !== 'production') resposta.debug_token = email_token;
  return res.json(resposta);
}

// NOVO: esqueci minha senha
export function esqueciSenha(req, res) {
  const { email } = req.body || {};
  if (!email) return res.status(400).json({ erro: 'Email obrigatorio' });

  // Sempre responde OK, mesmo se email nao existir (evita enumeracao)
  const user = db.prepare('SELECT * FROM users WHERE email = ?').get(email.toLowerCase().trim());
  if (!user) {
    return res.json({ ok: true, mensagem: 'Se o email existir, voce recebera um link em instantes.' });
  }

  const reset_token = gerarToken();
  const reset_expira_em = new Date(Date.now() + 60 * 60 * 1000).toISOString(); // 1h
  db.prepare('UPDATE users SET reset_token = ?, reset_expira_em = ? WHERE id = ?').run(reset_token, reset_expira_em, user.id);

  const url = APP_URL + '/resetar-senha.html?token=' + reset_token;
  enviarEmail({
    to: user.email,
    subject: 'Recuperacao de senha - Doce Gula',
    html: templateEmail({
      titulo: 'Recuperar senha',
      mensagem: 'Voce pediu para redefinir sua senha. O link abaixo expira em 1 hora. Se nao foi voce, ignore este email.',
      botaoTexto: 'Redefinir senha',
      botaoUrl: url
    })
  }).catch(err => console.error('Falha reset email:', err.message));

  const resposta = { ok: true, mensagem: 'Se o email existir, voce recebera um link em instantes.' };
  if (process.env.NODE_ENV !== 'production') resposta.debug_reset_token = reset_token;
  return res.json(resposta);
}

// NOVO: resetar senha (com token do email)
export async function resetarSenha(req, res, next) {
  try {
    const { token, senha_nova } = req.body || {};
    if (!token || !senha_nova) return res.status(400).json({ erro: 'Token e nova senha sao obrigatorios' });
    if (senha_nova.length < 8) return res.status(400).json({ erro: 'Senha deve ter no minimo 8 caracteres' });

    const user = db.prepare('SELECT * FROM users WHERE reset_token = ?').get(token);
    if (!user) return res.status(400).json({ erro: 'Token invalido' });
    if (!user.reset_expira_em || new Date(user.reset_expira_em) < new Date()) {
      return res.status(400).json({ erro: 'Token expirado. Solicite um novo.' });
    }

    const novoHash = await hashPassword(senha_nova);
    db.prepare('UPDATE users SET senha_hash = ?, reset_token = NULL, reset_expira_em = NULL WHERE id = ?').run(novoHash, user.id);
    revogarTodosDoUsuario(user.id);
    return res.json({ ok: true, mensagem: 'Senha alterada. Faca login com a nova senha.' });
  } catch (err) { next(err); }
}
export async function trocarEmail(req, res, next) {
  try {
    const { senha_atual, email_novo } = req.body || {};
    if (!senha_atual || !email_novo) return res.status(400).json({ erro: 'Senha e email sao obrigatorios' });
    if (!EMAIL_REGEX.test(email_novo)) return res.status(400).json({ erro: 'Email invalido' });

    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });

    const ok = await verifyPassword(senha_atual, user.senha_hash);
    if (!ok) return res.status(401).json({ erro: 'Senha incorreta' });

    const emailNorm = email_novo.toLowerCase().trim();
    if (emailNorm === user.email) return res.status(400).json({ erro: 'Novo email deve ser diferente do atual' });

    const existe = db.prepare('SELECT id FROM users WHERE email = ? AND id <> ?').get(emailNorm, user.id);
    if (existe) return res.status(409).json({ erro: 'Este email ja esta em uso' });

    db.prepare('UPDATE users SET email = ?, email_verificado = 1, email_token = NULL, reset_token = NULL, reset_expira_em = NULL WHERE id = ?').run(emailNorm, user.id);
    revogarTodosDoUsuario(user.id);
    return res.json({ ok: true, email: emailNorm, mensagem: 'Email alterado. Faca login novamente.' });
  } catch (err) { next(err); }
}