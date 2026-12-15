# setup-melhorias-p3.ps1 - Etapa 3: verificar email + reset senha
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- migrations ----------
New-File "src/config/migrations.js" @'
export function runMigrations(db) {
  const cols = db.prepare("PRAGMA table_info(users)").all().map(c => c.name);

  // Usuarios existentes: consideramos email verificado por padrao (grandfather)
  if (!cols.includes('email_verificado')) {
    db.exec("ALTER TABLE users ADD COLUMN email_verificado INTEGER NOT NULL DEFAULT 1");
    console.log('Migration: coluna email_verificado adicionada');
  }
  if (!cols.includes('email_token')) {
    db.exec("ALTER TABLE users ADD COLUMN email_token TEXT");
    console.log('Migration: coluna email_token adicionada');
  }
  if (!cols.includes('reset_token')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_token TEXT");
    console.log('Migration: coluna reset_token adicionada');
  }
  if (!cols.includes('reset_expira_em')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_expira_em DATETIME");
    console.log('Migration: coluna reset_expira_em adicionada');
  }
}
'@

# ---------- db.js com migrations ----------
New-File "src/config/db.js" @'
import Database from 'better-sqlite3';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import 'dotenv/config';
import { runMigrations } from './migrations.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const dbPath = process.env.DB_PATH || join(__dirname, '..', '..', 'database', 'docegula.db');
const db = new Database(dbPath);

db.pragma('journal_mode = WAL');
db.pragma('synchronous = NORMAL');
db.pragma('busy_timeout = 5000');
db.pragma('foreign_keys = ON');

const schemaPath = join(__dirname, '..', '..', 'database', 'schema.sql');
const schema = readFileSync(schemaPath, 'utf-8');
db.exec(schema);

// Aplica migracoes em tabelas existentes
runMigrations(db);

console.log(`SQLite conectado em: ${dbPath}`);

export default db;
'@

# ---------- mailer ----------
New-File "src/utils/mailer.js" @'
import nodemailer from 'nodemailer';

let transporter = null;
let modo = 'nao-iniciado';

async function getTransporter() {
  if (transporter) return transporter;

  // Producao: SMTP real
  if (process.env.SMTP_HOST) {
    transporter = nodemailer.createTransport({
      host: process.env.SMTP_HOST,
      port: Number(process.env.SMTP_PORT) || 587,
      secure: Number(process.env.SMTP_PORT) === 465,
      auth: {
        user: process.env.SMTP_USER,
        pass: process.env.SMTP_PASS
      }
    });
    modo = 'smtp-real';
    console.log('Mailer: SMTP real configurado (' + process.env.SMTP_HOST + ')');
    return transporter;
  }

  // Desenvolvimento: Ethereal (fake inbox)
  try {
    const testAccount = await nodemailer.createTestAccount();
    transporter = nodemailer.createTransport({
      host: 'smtp.ethereal.email',
      port: 587,
      secure: false,
      auth: { user: testAccount.user, pass: testAccount.pass }
    });
    modo = 'ethereal';
    console.log('Mailer: Ethereal (dev) configurado. Emails serao capturados.');
    return transporter;
  } catch (err) {
    console.warn('Mailer: falhou configurar Ethereal. Emails serao logados no console.');
    modo = 'console';
    return null;
  }
}

export async function enviarEmail({ to, subject, html }) {
  try {
    const t = await getTransporter();

    if (!t || modo === 'console') {
      console.log('========================================');
      console.log('[EMAIL SIMULADO - sem transporte]');
      console.log('Para:', to);
      console.log('Assunto:', subject);
      console.log('Conteudo HTML:', html.slice(0, 300) + '...');
      console.log('========================================');
      return { ok: true, modo: 'console' };
    }

    const info = await t.sendMail({
      from: process.env.SMTP_FROM || '"Doce Gula" <noreply@docegula.com>',
      to, subject, html
    });

    const previewUrl = nodemailer.getTestMessageUrl(info);
    if (previewUrl) {
      console.log('========================================');
      console.log('EMAIL ENVIADO - visualizar em:');
      console.log('  Para:', to);
      console.log('  Assunto:', subject);
      console.log('  Abrir:', previewUrl);
      console.log('========================================');
    } else {
      console.log('Email enviado para', to, '- assunto:', subject);
    }
    return { ok: true, previewUrl, modo };
  } catch (err) {
    console.error('Mailer erro:', err.message);
    return { ok: false, erro: err.message };
  }
}

export function templateEmail({ titulo, mensagem, botaoTexto, botaoUrl, rodape }) {
  const cor = '#C9184A';
  return [
    '<!DOCTYPE html><html><body style="margin:0;padding:0;background:#FFF7EF;font-family:Arial,sans-serif">',
    '<div style="max-width:560px;margin:2rem auto;background:#fff;border-radius:16px;overflow:hidden;box-shadow:0 4px 16px rgba(0,0,0,.08)">',
    '<div style="background:' + cor + ';padding:2rem;text-align:center;color:#fff">',
    '<h1 style="margin:0;font-family:Georgia,serif;font-size:2rem">Doce Gula</h1>',
    '</div>',
    '<div style="padding:2rem">',
    '<h2 style="margin:0 0 1rem;color:#2E1A16;font-size:1.4rem">' + titulo + '</h2>',
    '<p style="color:#555;line-height:1.6;margin:0 0 1.5rem">' + mensagem + '</p>',
    botaoUrl ? '<div style="text-align:center;margin:2rem 0"><a href="' + botaoUrl + '" style="display:inline-block;background:' + cor + ';color:#fff;padding:.85rem 1.75rem;border-radius:999px;text-decoration:none;font-weight:bold">' + botaoTexto + '</a></div>' : '',
    botaoUrl ? '<p style="color:#999;font-size:.85rem;text-align:center;margin:0">Se o botao nao funcionar, copie este link: <br><a href="' + botaoUrl + '" style="color:' + cor + ';word-break:break-all">' + botaoUrl + '</a></p>' : '',
    '</div>',
    '<div style="background:#FFF7EF;padding:1.5rem;text-align:center;color:#999;font-size:.85rem">',
    '<p style="margin:0">' + (rodape || 'Doce Gula - Lanches e Doces Artesanais') + '</p>',
    '</div>',
    '</div></body></html>'
  ].join('');
}
'@

# ---------- authController com verificacao + reset ----------
New-File "src/controllers/authController.js" @'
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
  const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });
  return res.json({
    token,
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
'@

# ---------- routes/auth ----------
New-File "src/routes/auth.js" @'
import { Router } from 'express';
import {
  registrar, login, refresh, logout, me, trocarSenha,
  verificarEmail, reenviarVerificacao, esqueciSenha, resetarSenha
} from '../controllers/authController.js';
import { autenticar } from '../middleware/auth.js';
import { authLimiter } from '../middleware/rateLimit.js';

const router = Router();
router.post('/register', authLimiter, registrar);
router.post('/login', authLimiter, login);
router.post('/refresh', refresh);
router.post('/logout', logout);
router.get('/me', autenticar, me);
router.patch('/senha', autenticar, trocarSenha);

// Novos
router.post('/verificar-email', verificarEmail);
router.post('/reenviar-verificacao', autenticar, reenviarVerificacao);
router.post('/esqueci-senha', authLimiter, esqueciSenha);
router.post('/resetar-senha', authLimiter, resetarSenha);

export default router;
'@

# ---------- server.js com 404 corrigido pra paths com ponto ----------
New-File "src/server.js" @'
import 'dotenv/config';
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import './config/db.js';
import { globalLimiter } from './middleware/rateLimit.js';
import { notFound, errorHandler } from './middleware/errorHandler.js';
import authRoutes from './routes/auth.js';
import categoryRoutes from './routes/categories.js';
import productRoutes from './routes/products.js';
import orderRoutes from './routes/orders.js';
import adminRoutes from './routes/admin.js';
import addressRoutes from './routes/addresses.js';
import couponRoutes from './routes/coupons.js';
import loyaltyRoutes from './routes/loyalty.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;
app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'", 'https://cdn.jsdelivr.net'],
      scriptSrcAttr: ["'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  }
}));
app.use(cors({ origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true, credentials: true }));
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);
app.use('/api/categorias', categoryRoutes);
app.use('/api/produtos', productRoutes);
app.use('/api/pedidos', orderRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/enderecos', addressRoutes);
app.use('/api/cupons', couponRoutes);
app.use('/api/fidelidade', loyaltyRoutes);

app.use(express.static(join(__dirname, '..', 'public')));
app.get('/api/health', (req, res) => res.json({ status: 'ok', servico: 'Doce Gula API', versao: '1.0.0' }));
app.get('/admin', (req, res) => res.redirect('/admin/'));

// 404: tudo que nao foi servido ate aqui (HTML, CSS, JS, imagens)
app.use((req, res, next) => {
  if (req.method === 'GET' && !req.path.startsWith('/api/')) {
    return res.status(404).sendFile(join(__dirname, '..', 'public', '404.html'));
  }
  next();
});

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Admin: http://localhost:${PORT}/admin/`);
});
'@

# ---------- verificar-email.html ----------
New-File "public/verificar-email.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Confirmar email - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/footer.css">
  <style>
    .auth-card { max-width: 480px; margin: 4rem auto; background: white; border-radius: 20px; padding: 2.5rem; text-align: center; box-shadow: 0 4px 24px rgba(0,0,0,.08); }
    .auth-card h1 { font-family: Fraunces, serif; font-size: 1.75rem; color: var(--primaria); margin-bottom: 1rem; }
    .auth-card p { color: var(--texto-secundario); margin-bottom: 1.5rem; }
    .auth-icon { font-size: 4rem; margin-bottom: 1rem; }
    .auth-spinner { width: 48px; height: 48px; border: 4px solid rgba(201,24,74,.2); border-top-color: var(--primaria); border-radius: 50%; margin: 0 auto 1.5rem; animation: spin 0.8s linear infinite; }
    @keyframes spin { to { transform: rotate(360deg); } }
  </style>
</head>
<body data-with-footer>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
    </div>
  </header>

  <main class="container">
    <div class="auth-card">
      <div class="auth-spinner" id="spinner"></div>
      <div class="auth-icon hidden" id="icone"></div>
      <h1 id="titulo">Confirmando email...</h1>
      <p id="mensagem">Aguarde um instante.</p>
      <a href="/" class="btn btn-primario hidden" id="btn-voltar">Ir para o cardapio</a>
    </div>
  </main>

  <script src="/js/api.js"></script>
  <script src="/js/footer.js"></script>
  <script src="/js/auth-pages.js"></script>
</body>
</html>
'@

# ---------- esqueci-senha.html ----------
New-File "public/esqueci-senha.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Esqueci minha senha - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/footer.css">
  <style>
    .auth-card { max-width: 480px; margin: 4rem auto; background: white; border-radius: 20px; padding: 2.5rem; box-shadow: 0 4px 24px rgba(0,0,0,.08); }
    .auth-card h1 { font-family: Fraunces, serif; font-size: 1.75rem; color: var(--primaria); margin-bottom: .5rem; }
    .auth-card p { color: var(--texto-secundario); margin-bottom: 1.5rem; font-size: .95rem; }
  </style>
</head>
<body data-with-footer>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
      <a href="/" class="btn btn-ghost">Voltar</a>
    </div>
  </header>

  <main class="container">
    <div class="auth-card">
      <h1>Esqueci minha senha</h1>
      <p>Digite seu email cadastrado e enviaremos um link para voce criar uma nova senha.</p>
      <form id="form-esqueci" class="form">
        <label>Email <input type="email" id="email" required autocomplete="email" placeholder="seu@email.com"></label>
        <button type="submit" class="btn btn-primario btn-block" id="btn-enviar">Enviar link</button>
      </form>
      <div id="sucesso" class="hidden" style="background:#D9F2E4;color:#2FA36B;padding:1rem;border-radius:10px;margin-top:1rem;font-weight:600">Email enviado! Verifique sua caixa de entrada (e o spam).</div>
      <div id="debug" class="hidden" style="margin-top:1rem;font-size:.85rem;color:#666;background:#FFF7EF;padding:.75rem;border-radius:8px"></div>
    </div>
  </main>

  <script src="/js/api.js"></script>
  <script src="/js/footer.js"></script>
  <script src="/js/auth-pages.js"></script>
</body>
</html>
'@

# ---------- resetar-senha.html ----------
New-File "public/resetar-senha.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Redefinir senha - Doce Gula</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/footer.css">
  <style>
    .auth-card { max-width: 480px; margin: 4rem auto; background: white; border-radius: 20px; padding: 2.5rem; box-shadow: 0 4px 24px rgba(0,0,0,.08); }
    .auth-card h1 { font-family: Fraunces, serif; font-size: 1.75rem; color: var(--primaria); margin-bottom: .5rem; }
    .auth-card p { color: var(--texto-secundario); margin-bottom: 1.5rem; font-size: .95rem; }
  </style>
</head>
<body data-with-footer>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo">Doce Gula</a>
    </div>
  </header>

  <main class="container">
    <div class="auth-card">
      <h1>Redefinir senha</h1>
      <p>Escolha uma nova senha com no minimo 8 caracteres.</p>
      <form id="form-reset" class="form">
        <label>Nova senha <input type="password" id="senha-nova" required minlength="8" autocomplete="new-password"></label>
        <label>Confirmar senha <input type="password" id="senha-conf" required minlength="8" autocomplete="new-password"></label>
        <button type="submit" class="btn btn-primario btn-block" id="btn-salvar">Salvar nova senha</button>
      </form>
      <div id="sucesso" class="hidden" style="background:#D9F2E4;color:#2FA36B;padding:1rem;border-radius:10px;margin-top:1rem;font-weight:600">Senha alterada! <a href="/" style="color:#2FA36B;text-decoration:underline">Fazer login</a></div>
    </div>
  </main>

  <script src="/js/api.js"></script>
  <script src="/js/footer.js"></script>
  <script src="/js/auth-pages.js"></script>
</body>
</html>
'@

# ---------- auth-pages.js ----------
New-File "public/js/auth-pages.js" @'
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
'@

# ---------- index.html: link "Esqueci senha" no modal ----------
$idxPath = Join-Path (Get-Location) "public\index.html"
if (Test-Path $idxPath) {
    $c = Get-Content $idxPath -Raw
    $old = '<p class="login-toggle"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a></p>'
    $new = '<p class="login-toggle" style="display:flex;justify-content:space-between;gap:.5rem;flex-wrap:wrap"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a><a href="/esqueci-senha.html" style="color:var(--texto-secundario)">Esqueci minha senha</a></p>'
    if ($c.Contains($old)) {
        $c = $c.Replace($old, $new)
        [System.IO.File]::WriteAllText($idxPath, $c, $utf8)
        Write-Host "OK  public/index.html (link esqueci senha)" -ForegroundColor Green
    }
}

# ---------- conta.html: banner verificacao ----------
$contaPath = Join-Path (Get-Location) "public\conta.html"
if (Test-Path $contaPath) {
    $c = Get-Content $contaPath -Raw
    if (-not $c.Contains('id="verify-banner"')) {
        $c = $c -replace '<h1>Minha conta</h1>', '<h1>Minha conta</h1>
    <div id="verify-banner" class="hidden" style="background:#FFF2D9;border-left:4px solid #E8A93F;padding:1rem 1.25rem;border-radius:10px;margin-bottom:1.5rem;display:flex;justify-content:space-between;align-items:center;gap:1rem;flex-wrap:wrap">
      <div><strong style="color:#B37B00">Email nao confirmado.</strong><br><small style="color:#666">Confirme para receber promocoes e recuperar senha.</small></div>
      <button id="btn-reenviar" class="btn-mini" style="background:#E8A93F;color:white;border:none;padding:.5rem 1rem;border-radius:8px;font-weight:600;cursor:pointer">Reenviar email</button>
    </div>'
        [System.IO.File]::WriteAllText($contaPath, $c, $utf8)
        Write-Host "OK  public/conta.html (banner verificacao)" -ForegroundColor Green
    }
}

# ---------- conta.js: logica do banner ----------
$contaJsPath = Join-Path (Get-Location) "public\js\conta.js"
if (Test-Path $contaJsPath) {
    $c = Get-Content $contaJsPath -Raw
    if (-not $c.Contains('verificarBannerEmail')) {
        $c = $c.Replace(
            'document.addEventListener(''DOMContentLoaded'', () => {
  if (!getUsuario()) { location.href = ''/?login=1''; return; }',
            'document.addEventListener(''DOMContentLoaded'', async () => {
  if (!getUsuario()) { location.href = ''/?login=1''; return; }
  await verificarBannerEmail();'
        )
        $c = $c + @'

async function verificarBannerEmail() {
  try {
    const data = await apiFetch('/auth/me');
    if (data.user.email_verificado) return;
    const banner = document.getElementById('verify-banner');
    if (!banner) return;
    banner.classList.remove('hidden');
    document.getElementById('btn-reenviar').addEventListener('click', async (e) => {
      const btn = e.target;
      btn.disabled = true; btn.textContent = 'Enviando...';
      try {
        const r = await apiFetch('/auth/reenviar-verificacao', { method: 'POST' });
        if (r.debug_token) {
          toast('Email reenviado (dev: link no console do servidor)');
        } else {
          toast('Email reenviado! Verifique sua caixa.');
        }
        btn.textContent = 'Enviado';
      } catch (err) {
        toast(err.message, 'erro');
        btn.disabled = false; btn.textContent = 'Reenviar email';
      }
    });
  } catch {}
}
'@
        [System.IO.File]::WriteAllText($contaJsPath, $c, $utf8)
        Write-Host "OK  public/js/conta.js (logica banner)" -ForegroundColor Green
    }
}

# ---------- Testes ----------
New-File "tests/api-p3.spec.js" @'
import { test, expect } from '@playwright/test';

test.describe('Verificacao de email', () => {
  test('register retorna debug_token em dev', async ({ request }) => {
    const email = 'verif-' + Date.now() + '@test.com';
    const r = await request.post('/api/auth/register', { data: { nome: 'Verif User', email, senha: 'senha123' } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.user.email_verificado).toBeFalsy();
    expect(data.debug_token).toBeTruthy();
  });

  test('verificar com token valido funciona', async ({ request }) => {
    const email = 'verif2-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Verif2', email, senha: 'senha123' } });
    const token = (await reg.json()).debug_token;

    const v = await request.post('/api/auth/verificar-email', { data: { token } });
    expect(v.ok()).toBeTruthy();

    const login = await request.post('/api/auth/login', { data: { email, senha: 'senha123' } });
    expect(login.ok()).toBeTruthy();
    const ld = await login.json();
    expect(ld.user.email_verificado).toBe(true);
  });

  test('verificar com token invalido retorna 400', async ({ request }) => {
    const r = await request.post('/api/auth/verificar-email', { data: { token: 'invalido123' } });
    expect(r.status()).toBe(400);
  });
});

test.describe('Recuperacao de senha', () => {
  test('esqueci-senha retorna OK mesmo com email inexistente', async ({ request }) => {
    const r = await request.post('/api/auth/esqueci-senha', { data: { email: 'naoexiste-' + Date.now() + '@test.com' } });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).ok).toBe(true);
  });

  test('fluxo completo: esqueci + reset + login com nova senha', async ({ request }) => {
    const email = 'reset-' + Date.now() + '@test.com';
    await request.post('/api/auth/register', { data: { nome: 'Reset User', email, senha: 'senhaAntiga123' } });

    const esq = await request.post('/api/auth/esqueci-senha', { data: { email } });
    expect(esq.ok()).toBeTruthy();
    const debugToken = (await esq.json()).debug_reset_token;
    expect(debugToken).toBeTruthy();

    const reset = await request.post('/api/auth/resetar-senha', { data: { token: debugToken, senha_nova: 'senhaNova456' } });
    expect(reset.ok()).toBeTruthy();

    const loginAntigo = await request.post('/api/auth/login', { data: { email, senha: 'senhaAntiga123' } });
    expect(loginAntigo.status()).toBe(401);

    const loginNovo = await request.post('/api/auth/login', { data: { email, senha: 'senhaNova456' } });
    expect(loginNovo.ok()).toBeTruthy();
  });

  test('reset com token invalido retorna 400', async ({ request }) => {
    const r = await request.post('/api/auth/resetar-senha', { data: { token: 'invalido', senha_nova: 'novaSenha123' } });
    expect(r.status()).toBe(400);
  });

  test('reset com senha curta retorna 400', async ({ request }) => {
    const email = 'curta-' + Date.now() + '@test.com';
    await request.post('/api/auth/register', { data: { nome: 'Curta', email, senha: 'senha123' } });
    const esq = await request.post('/api/auth/esqueci-senha', { data: { email } });
    const token = (await esq.json()).debug_reset_token;
    const r = await request.post('/api/auth/resetar-senha', { data: { token, senha_nova: 'curta' } });
    expect(r.status()).toBe(400);
  });
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Melhorias Parte 3 aplicadas!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Migrations (novas colunas em users)" -ForegroundColor White
Write-Host "  2. Mailer com Ethereal (dev) ou SMTP real (prod)" -ForegroundColor White
Write-Host "  3. POST /api/auth/verificar-email" -ForegroundColor White
Write-Host "  4. POST /api/auth/reenviar-verificacao" -ForegroundColor White
Write-Host "  5. POST /api/auth/esqueci-senha" -ForegroundColor White
Write-Host "  6. POST /api/auth/resetar-senha" -ForegroundColor White
Write-Host "  7. Paginas: /verificar-email.html, /esqueci-senha.html, /resetar-senha.html" -ForegroundColor White
Write-Host "  8. Link 'Esqueci minha senha' no modal de login" -ForegroundColor White
Write-Host "  9. Banner de verificacao em Minha Conta" -ForegroundColor White
Write-Host "  10. Testes: +8 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 52 passed)" -ForegroundColor Yellow
Write-Host "  3) Verifique o console do servidor quando registrar um usuario - vai aparecer o link do Ethereal" -ForegroundColor Yellow