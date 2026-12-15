# fix-jti.ps1 - Adiciona jti (JWT ID) para tokens unicos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$conteudo = @'
import 'dotenv/config';
import jwt from 'jsonwebtoken';
import { randomBytes, createHash, randomUUID } from 'node:crypto';
import db from '../config/db.js';

const SECRET = process.env.JWT_SECRET;
const EXPIRES_IN = process.env.JWT_EXPIRES_IN || '15m';
const REFRESH_DAYS = 7;

if (!SECRET) throw new Error('JWT_SECRET nao definido no .env');

export function gerarAccessToken(payload) {
  // jti: JWT ID unico. Garante que dois tokens gerados no mesmo segundo
  // (mesmo iat e exp) sejam diferentes byte a byte.
  return jwt.sign({ ...payload, jti: randomUUID() }, SECRET, { expiresIn: EXPIRES_IN });
}

export function verificarToken(token) {
  return jwt.verify(token, SECRET);
}

function hashToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

export function gerarRefreshToken(userId) {
  const token = randomBytes(64).toString('hex');
  const expiraEm = new Date(Date.now() + REFRESH_DAYS * 24 * 60 * 60 * 1000).toISOString();
  db.prepare('INSERT INTO refresh_tokens (user_id, token_hash, expira_em) VALUES (?, ?, ?)').run(userId, hashToken(token), expiraEm);
  return { token, expiraEm };
}

export function verificarRefreshToken(token) {
  const hash = hashToken(token);
  const row = db.prepare('SELECT * FROM refresh_tokens WHERE token_hash = ?').get(hash);
  if (!row) return null;
  if (new Date(row.expira_em) < new Date()) {
    db.prepare('DELETE FROM refresh_tokens WHERE id = ?').run(row.id);
    return null;
  }
  return row;
}

export function revogarRefreshToken(token) {
  db.prepare('DELETE FROM refresh_tokens WHERE token_hash = ?').run(hashToken(token));
}

export function revogarTodosDoUsuario(userId) {
  db.prepare('DELETE FROM refresh_tokens WHERE user_id = ?').run(userId);
}
'@

$path = Join-Path (Get-Location) "src\utils\jwt.js"
[System.IO.File]::WriteAllText($path, $conteudo, $utf8)
Write-Host "OK  src/utils/jwt.js (jti adicionado)" -ForegroundColor Green