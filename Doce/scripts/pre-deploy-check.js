import 'dotenv/config';
import db from '../src/config/db.js';
import { existsSync, statSync } from 'node:fs';

console.log('');
console.log('=== CHECKLIST PRE-DEPLOY ===');

let problemas = 0;
let avisos = 0;

function ok(msg) { console.log('  OK      ' + msg); }
function warn(msg) { console.log('  AVISO   ' + msg); avisos++; }
function bad(msg) { console.log('  FALHA   ' + msg); problemas++; }

// 1. JWT_SECRET
const secret = process.env.JWT_SECRET || '';
if (!secret) bad('JWT_SECRET vazio');
else if (secret.length < 32) bad('JWT_SECRET tem ' + secret.length + ' chars (min 32)');
else if (secret.length < 64) warn('JWT_SECRET tem ' + secret.length + ' chars (recomendado 64+)');
else ok('JWT_SECRET forte (' + secret.length + ' chars)');

// 2. NODE_ENV
if (process.env.NODE_ENV === 'production') ok('NODE_ENV=production');
else warn('NODE_ENV=' + (process.env.NODE_ENV || 'development') + ' (mude para production no servidor)');

// 3. APP_URL
const appUrl = process.env.APP_URL || '';
if (!appUrl) warn('APP_URL nao definido (emails vao apontar para localhost)');
else if (appUrl.includes('localhost')) warn('APP_URL aponta para localhost (' + appUrl + ')');
else ok('APP_URL=' + appUrl);

// 4. SMTP
if (!process.env.SMTP_HOST) warn('SMTP_HOST nao definido (emails vao pro Ethereal, nao pro cliente)');
else ok('SMTP_HOST=' + process.env.SMTP_HOST);

// 5. Admin password
const admins = db.prepare("SELECT id, email FROM users WHERE role = 'admin'").all();
if (admins.length === 0) bad('Nenhum admin cadastrado');
else if (admins.length === 1) ok('1 admin: ' + admins[0].email);
else warn(admins.length + ' admins cadastrados');

// 6. Produtos de teste restantes?
const suspeitos = db.prepare(
  "SELECT nome FROM products WHERE nome LIKE '%Test%' OR nome LIKE '%Addon%' OR nome LIKE '%Min %' OR nome LIKE '%Fid %' OR nome LIKE '%Bairro%' OR nome LIKE '%Cozinha%' OR nome LIKE '%ProdA%' OR nome LIKE '%ProdB%'"
).all();
if (suspeitos.length > 0) {
  bad(suspeitos.length + ' produtos parecem de teste. Rode: npm run clean:all && npm run seed:cardapio');
  suspeitos.slice(0, 3).forEach(s => console.log('      Ex: ' + s.nome));
} else ok('Nenhum produto de teste no banco');

// 7. Usuarios de teste restantes?
const testUsers = db.prepare("SELECT COUNT(*) as t FROM users WHERE email LIKE '%@test.com' OR email LIKE '%@teste.com' OR email LIKE '%@example.com'").get().t;
if (testUsers > 0) bad(testUsers + ' usuarios de teste no banco. Rode: npm run clean:all');
else ok('Nenhum usuario de teste');

// 8. Pedidos de teste?
const ordersTotal = db.prepare('SELECT COUNT(*) as t FROM orders').get().t;
if (ordersTotal > 20) warn(ordersTotal + ' pedidos no banco (parecem de teste). Rode: npm run clean:all');
else ok(ordersTotal + ' pedidos no banco');

// 9. Categorias oficiais
const catsTotal = db.prepare('SELECT COUNT(*) as t FROM categories').get().t;
if (catsTotal >= 10) ok(catsTotal + ' categorias (parece o cardapio oficial)');
else warn(catsTotal + ' categorias (rode npm run seed:cardapio para recriar)');

// 10. Produtos oficiais
const prodTotal = db.prepare('SELECT COUNT(*) as t FROM products').get().t;
if (prodTotal >= 100) ok(prodTotal + ' produtos (cardapio oficial)');
else if (prodTotal === 0) bad('Nenhum produto no banco. Rode: npm run seed:cardapio');
else warn(prodTotal + ' produtos (esperado ~119 do cardapio oficial)');

// 11. Backup existe?
if (existsSync('./backups')) ok('Pasta backups/ existe');
else warn('Pasta backups/ nao existe (rode: npm run backup)');

// 12. DB size
if (existsSync('./database/docegula.db')) {
  const size = (statSync('./database/docegula.db').size / 1024).toFixed(1);
  ok('Banco: ' + size + ' KB');
} else bad('database/docegula.db nao existe');

console.log('');
console.log('========================================');
if (problemas === 0 && avisos === 0) {
  console.log('  TUDO PRONTO! Pode hospedar.');
} else if (problemas === 0) {
  console.log('  ' + avisos + ' aviso(s). Resolva idealmente antes de hospedar.');
} else {
  console.log('  ' + problemas + ' falha(s) critica(s) + ' + avisos + ' aviso(s).');
  console.log('  NAO HOSPEDE ainda. Resolva as FALHAS primeiro.');
}
console.log('========================================');
console.log('');
if (problemas > 0) process.exit(1);