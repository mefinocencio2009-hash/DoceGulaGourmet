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