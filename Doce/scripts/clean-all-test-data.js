import 'dotenv/config';
import db from '../src/config/db.js';

console.log('');
console.log('=== Limpando TODOS os dados de teste ===');

const antes = {
  users: db.prepare('SELECT COUNT(*) as t FROM users').get().t,
  products: db.prepare('SELECT COUNT(*) as t FROM products').get().t,
  categories: db.prepare('SELECT COUNT(*) as t FROM categories').get().t,
  orders: db.prepare('SELECT COUNT(*) as t FROM orders').get().t,
  coupons: db.prepare('SELECT COUNT(*) as t FROM coupons').get().t,
  zones: db.prepare('SELECT COUNT(*) as t FROM delivery_zones').get().t,
  addons: db.prepare('SELECT COUNT(*) as t FROM product_addons').get().t
};

console.log('');
console.log('Antes:');
console.log('  users:        ' + antes.users);
console.log('  products:     ' + antes.products);
console.log('  categories:   ' + antes.categories);
console.log('  orders:       ' + antes.orders);
console.log('  coupons:      ' + antes.coupons);
console.log('  zones:        ' + antes.zones);
console.log('  addons:       ' + antes.addons);

const tx = db.transaction(() => {
  db.prepare('DELETE FROM order_item_addons').run();
  db.prepare('DELETE FROM order_items').run();
  db.prepare('DELETE FROM orders').run();
  db.prepare('DELETE FROM loyalty_rewards').run();
  db.prepare('DELETE FROM product_addons').run();
  db.prepare('DELETE FROM products').run();
  db.prepare('DELETE FROM categories').run();
  db.prepare('DELETE FROM coupons').run();
  db.prepare('DELETE FROM delivery_zones').run();
  db.prepare('DELETE FROM addresses').run();
  db.prepare('DELETE FROM refresh_tokens').run();
  db.prepare("DELETE FROM users WHERE role <> 'admin'").run();
});
tx();

console.log('');
console.log('OK  Todos os dados de teste removidos');
console.log('    - pedidos, itens, adicionais de item');
console.log('    - cupons (todos, inclusive BEMVINDO10)');
console.log('    - bairros / zonas de entrega');
console.log('    - produtos, categorias, adicionais');
console.log('    - fidelidade, enderecos, refresh tokens');
console.log('    - usuarios cliente (admin preservado)');

const admins = db.prepare("SELECT id, nome, email FROM users WHERE role = 'admin'").all();
console.log('');
console.log('Admin preservado:');
for (const a of admins) console.log('  #' + a.id + ' ' + a.nome + ' <' + a.email + '>');

console.log('');
console.log('PROXIMO PASSO: npm run seed:cardapio   (recria o cardapio oficial)');