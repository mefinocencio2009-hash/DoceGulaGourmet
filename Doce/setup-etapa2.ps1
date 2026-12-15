# setup-etapa2.ps1 - Etapa 2: Autenticacao (scrypt + JWT + rotas + seed admin)
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

New-File "package.json" @'
{
  "name": "doce-gula",
  "version": "1.0.0",
  "description": "Loja de lanches e doces - Doce Gula",
  "type": "module",
  "main": "src/server.js",
  "scripts": {
    "dev": "nodemon src/server.js",
    "start": "node src/server.js",
    "db:reset": "node -e \"const fs=require('fs');const p='database/docegula.db';if(fs.existsSync(p))fs.unlinkSync(p);console.log('Banco apagado. Ele sera recriado ao subir o servidor.');\"",
    "seed:admin": "node scripts/seed-admin.js"
  },
  "keywords": ["lanches", "doces", "delivery"],
  "author": "Doce Gula",
  "license": "ISC"
}
'@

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

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;

app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  }
}));

app.use(cors({
  origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true,
  credentials: true
}));

app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);

app.use(express.static(join(__dirname, '..', 'public')));

app.get('/api/health', (req, res) => {
  res.json({
    status: 'ok',
    servico: 'Doce Gula API',
    versao: '1.0.0',
    ambiente: process.env.NODE_ENV || 'development',
    timestamp: new Date().toISOString()
  });
});

app.get('/', (req, res) => {
  res.sendFile(join(__dirname, '..', 'public', 'index.html'));
});

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/api/health`);
});
'@

New-File "src/utils/password.js" @'
import { scrypt, randomBytes, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const scryptAsync = promisify(scrypt);
const KEY_LEN = 64;

export async function hashPassword(password) {
  const salt = randomBytes(16);
  const hash = await scryptAsync(password, salt, KEY_LEN);
  return salt.toString('base64url') + '.' + hash.toString('base64url');
}

export async function verifyPassword(password, stored) {
  if (!stored || typeof stored !== 'string') return false;
  const parts = stored.split('.');
  if (parts.length !== 2) return false;
  const [saltB64, hashB64] = parts;
  if (!saltB64 || !hashB64) return false;
  const salt = Buffer.from(saltB64, 'base64url');
  const expected = Buffer.from(hashB64, 'base64url');
  const actual = await scryptAsync(password, salt, expected.length);
  return timingSafeEqual(actual, expected);
}
'@

New-File "src/utils/jwt.js" @'
import 'dotenv/config';
import jwt from 'jsonwebtoken';

const SECRET = process.env.JWT_SECRET;
const EXPIRES_IN = process.env.JWT_EXPIRES_IN || '15m';

if (!SECRET) {
  throw new Error('JWT_SECRET nao definido no .env');
}

export function gerarAccessToken(payload) {
  return jwt.sign(payload, SECRET, { expiresIn: EXPIRES_IN });
}

export function verificarToken(token) {
  return jwt.verify(token, SECRET);
}
'@

New-File "src/middleware/auth.js" @'
import { verificarToken } from '../utils/jwt.js';

export function autenticar(req, res, next) {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) {
    return res.status(401).json({ erro: 'Token nao fornecido' });
  }
  const token = header.slice(7).trim();
  try {
    req.user = verificarToken(token);
    next();
  } catch (err) {
    if (err.name === 'TokenExpiredError') {
      return res.status(401).json({ erro: 'Token expirado' });
    }
    return res.status(401).json({ erro: 'Token invalido' });
  }
}

export function autorizarAdmin(req, res, next) {
  if (!req.user || req.user.role !== 'admin') {
    return res.status(403).json({ erro: 'Acesso restrito a administradores' });
  }
  next();
}
'@

New-File "src/controllers/authController.js" @'
import db from '../config/db.js';
import { hashPassword, verifyPassword } from '../utils/password.js';
import { gerarAccessToken } from '../utils/jwt.js';

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export async function registrar(req, res, next) {
  try {
    const { nome, email, telefone, senha } = req.body || {};

    if (!nome || !email || !senha) {
      return res.status(400).json({ erro: 'Nome, email e senha sao obrigatorios' });
    }
    if (!EMAIL_REGEX.test(email)) {
      return res.status(400).json({ erro: 'Email invalido' });
    }
    if (senha.length < 6) {
      return res.status(400).json({ erro: 'Senha deve ter no minimo 6 caracteres' });
    }

    const emailNorm = email.toLowerCase().trim();

    const existente = db.prepare('SELECT id FROM users WHERE email = ?').get(emailNorm);
    if (existente) {
      return res.status(409).json({ erro: 'Email ja cadastrado' });
    }

    const senha_hash = await hashPassword(senha);

    const info = db.prepare(
      "INSERT INTO users (nome, email, telefone, senha_hash, role) VALUES (?, ?, ?, ?, 'cliente')"
    ).run(nome.trim(), emailNorm, telefone || null, senha_hash);

    const user = db.prepare('SELECT id, nome, email, telefone, role FROM users WHERE id = ?').get(info.lastInsertRowid);

    const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });

    return res.status(201).json({ user, token });
  } catch (err) {
    next(err);
  }
}

export async function login(req, res, next) {
  try {
    const { email, senha } = req.body || {};
    if (!email || !senha) {
      return res.status(400).json({ erro: 'Email e senha sao obrigatorios' });
    }

    const emailNorm = email.toLowerCase().trim();
    const user = db.prepare('SELECT * FROM users WHERE email = ?').get(emailNorm);

    if (!user) {
      return res.status(401).json({ erro: 'Credenciais invalidas' });
    }

    const ok = await verifyPassword(senha, user.senha_hash);
    if (!ok) {
      return res.status(401).json({ erro: 'Credenciais invalidas' });
    }

    const token = gerarAccessToken({ id: user.id, email: user.email, role: user.role });

    return res.json({
      user: {
        id: user.id,
        nome: user.nome,
        email: user.email,
        telefone: user.telefone,
        role: user.role
      },
      token
    });
  } catch (err) {
    next(err);
  }
}

export function me(req, res) {
  const user = db.prepare(
    'SELECT id, nome, email, telefone, role, criado_em FROM users WHERE id = ?'
  ).get(req.user.id);
  if (!user) return res.status(404).json({ erro: 'Usuario nao encontrado' });
  return res.json({ user });
}
'@

New-File "src/routes/auth.js" @'
import { Router } from 'express';
import { registrar, login, me } from '../controllers/authController.js';
import { autenticar } from '../middleware/auth.js';
import { authLimiter } from '../middleware/rateLimit.js';

const router = Router();

router.post('/register', authLimiter, registrar);
router.post('/login', authLimiter, login);
router.get('/me', autenticar, me);

export default router;
'@

New-File "scripts/seed-admin.js" @'
import 'dotenv/config';
import db from '../src/config/db.js';
import { hashPassword } from '../src/utils/password.js';

const email = (process.argv[2] || 'admin@docegula.com').toLowerCase().trim();
const senha = process.argv[3] || 'admin123';
const nome = process.argv[4] || 'Admin Doce Gula';

const existente = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
if (existente) {
  console.log('Usuario ' + email + ' ja existe (id ' + existente.id + '). Nada a fazer.');
  process.exit(0);
}

const senha_hash = await hashPassword(senha);
const info = db.prepare(
  "INSERT INTO users (nome, email, senha_hash, role) VALUES (?, ?, ?, 'admin')"
).run(nome, email, senha_hash);

console.log('Admin criado com sucesso:');
console.log('  id:', info.lastInsertRowid);
console.log('  nome:', nome);
console.log('  email:', email);
console.log('  senha:', senha);
console.log('');
console.log('IMPORTANTE: troque a senha em producao.');
'@

Write-Host ""
Write-Host "Etapa 2 pronta: 8 arquivos criados/atualizados." -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora rode:" -ForegroundColor Yellow
Write-Host "  1) npm run seed:admin" -ForegroundColor Yellow
Write-Host "  2) npm run dev" -ForegroundColor Yellow
Write-Host ""
Write-Host "Login admin padrao:" -ForegroundColor Yellow
Write-Host "  email: admin@docegula.com" -ForegroundColor Yellow
Write-Host "  senha: admin123" -ForegroundColor Yellow