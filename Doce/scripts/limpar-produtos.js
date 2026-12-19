import 'dotenv/config';
import db from '../src/config/db.js';

const total = db.prepare('SELECT COUNT(*) as t FROM products').get().t;
console.log('');
console.log('Total de produtos atuais: ' + total);

if (total === 0) {
  console.log('Nada para deletar.');
  process.exit(0);
}

const tx = db.transaction(() => {
  db.prepare('DELETE FROM products').run();
});
tx();

console.log('OK  ' + total + ' produtos deletados');
console.log('');
console.log('Categorias mantidas:');
const cats = db.prepare('SELECT id, nome FROM categories ORDER BY ordem').all();
for (const c of cats) console.log('  #' + c.id + ' ' + c.nome);
console.log('');
console.log('Pedidos antigos preservados (snapshot).');
console.log('Pronto! Agora cadastre os produtos reais em /admin/produtos.html');