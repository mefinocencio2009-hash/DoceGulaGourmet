# setup-cardapio-completo.ps1 - Cardapio completo (impresso + online)
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

$js = @'
import 'dotenv/config';
import db from '../src/config/db.js';

console.log('');
console.log('=== Limpando produtos e categorias antigos ===');
const tx = db.transaction(() => {
  db.prepare('DELETE FROM products').run();
  db.prepare('DELETE FROM categories').run();
});
tx();
console.log('OK  produtos e categorias limpos');

// ============================================================
// CATEGORIAS
// ============================================================
const categorias = [
  { nome: 'Hamb\u00fargueres Tradicionais', ordem: 1 },
  { nome: 'Hamb\u00fargueres Artesanais', ordem: 2 },
  { nome: 'Hot Dog', ordem: 3 },
  { nome: 'Pizzas Salgadas', ordem: 4 },
  { nome: 'Pizzas Doces', ordem: 5 },
  { nome: 'Past\u00e9is', ordem: 6 },
  { nome: 'Macarr\u00e3o na Chapa', ordem: 7 },
  { nome: 'Por\u00e7\u00f5es', ordem: 8 },
  { nome: 'Sobremesas', ordem: 9 },
  { nome: 'A\u00e7a\u00ed', ordem: 10 },
  { nome: 'Bebidas', ordem: 11 },
  { nome: 'Combos', ordem: 12 }
];

const catIds = {};
for (const c of categorias) {
  const info = db.prepare('INSERT INTO categories (nome, ordem, ativo) VALUES (?, ?, 1)').run(c.nome, c.ordem);
  catIds[c.nome] = info.lastInsertRowid;
}
console.log('OK  ' + categorias.length + ' categorias criadas');

// ============================================================
// IMAGENS (Unsplash)
// ============================================================
const U = '?auto=format&fit=crop&w=600&h=450&q=80';
const IMG = {
  // Burgers
  burger1: 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd' + U,
  burger2: 'https://images.unsplash.com/photo-1571091718767-18b5b1457add' + U,
  burger3: 'https://images.unsplash.com/photo-1550547660-d9450f859349' + U,
  burger4: 'https://images.unsplash.com/photo-1586190848861-99aa4a171e90' + U,
  burger5: 'https://images.unsplash.com/photo-1553979459-d2229ba7433b' + U,
  burger6: 'https://images.unsplash.com/photo-1572802419224-296b0aeee0d9' + U,
  burger7: 'https://images.unsplash.com/photo-1594212699903-ec8a3eca50f5' + U,
  burger8: 'https://images.unsplash.com/photo-1561758033-d89a9ad46330' + U,
  // Hot dog
  hotdog1: 'https://images.unsplash.com/photo-1612392062631-94dd858cba88' + U,
  hotdog2: 'https://images.unsplash.com/photo-1619740455993-9e612b1af08a' + U,
  hotdog3: 'https://images.unsplash.com/photo-1599487488170-d11ec9c172f0' + U,
  // Pizzas
  pizza1: 'https://images.unsplash.com/photo-1513104890138-7c749659a591' + U,
  pizza2: 'https://images.unsplash.com/photo-1565299624946-b28f40a0ae38' + U,
  pizza3: 'https://images.unsplash.com/photo-1574071318508-1cdbab80d002' + U,
  pizza4: 'https://images.unsplash.com/photo-1593560708920-61dd98c46a4e' + U,
  pizza5: 'https://images.unsplash.com/photo-1571407970349-bc81e7e96d47' + U,
  pizzaDoce1: 'https://images.unsplash.com/photo-1571877227200-a0d98ea607e9' + U,
  pizzaDoce2: 'https://images.unsplash.com/photo-1563805042-7684c019e1cb' + U,
  // Pasteis
  pastel1: 'https://images.unsplash.com/photo-1601050690597-df0568f70950' + U,
  pastel2: 'https://images.unsplash.com/photo-1626700051175-6818013e1d4f' + U,
  // Macarrao
  macarrao1: 'https://images.unsplash.com/photo-1551183053-bf91a1d81141' + U,
  macarrao2: 'https://images.unsplash.com/photo-1563379926898-05f4575a45d8' + U,
  // Porcoes
  fritas1: 'https://images.unsplash.com/photo-1573080496219-bb080dd4f877' + U,
  fritas2: 'https://images.unsplash.com/photo-1576107232684-1279f3908594' + U,
  fritas3: 'https://images.unsplash.com/photo-1630384060421-cb20d0e0649d' + U,
  caixa1: 'https://images.unsplash.com/photo-1541592106381-b31e9677c0e5' + U,
  // Acai
  acai1: 'https://images.unsplash.com/photo-1590301157890-4810ed352733' + U,
  acai2: 'https://images.unsplash.com/photo-1511690743698-d9d85f2fbf38' + U,
  // Sobremesas
  sobBolo: 'https://images.unsplash.com/photo-1578985545062-69928b1d9587' + U,
  sobBrownie: 'https://images.unsplash.com/photo-1606313564200-e75d5e30476c' + U,
  sobVulcao: 'https://images.unsplash.com/photo-1624353365286-3f8d62daad51' + U,
  sobCopo: 'https://images.unsplash.com/photo-1488477181946-6428a0291777' + U,
  sobChocolate: 'https://images.unsplash.com/photo-1511381939415-e44015466834' + U,
  sobPave: 'https://images.unsplash.com/photo-1524351199678-941a58a3df50' + U,
  sobCone: 'https://images.unsplash.com/photo-1563805042-7684c019e1cb' + U,
  sobDocinho: 'https://images.unsplash.com/photo-1511381939415-e44015466834' + U,
  sobPote: 'https://images.unsplash.com/photo-1488477181946-6428a0291777' + U,
  sobBombom: 'https://images.unsplash.com/photo-1511381939415-e44015466834' + U,
  // Bebidas
  bebAgua: 'https://images.unsplash.com/photo-1560023907-5f339617ea30' + U,
  bebAguaGas: 'https://images.unsplash.com/photo-1548839140-29a749e1cf4d' + U,
  bebRefri: 'https://images.unsplash.com/photo-1554866585-cd94860890b7' + U,
  bebCoca: 'https://images.unsplash.com/photo-1581636625402-29b2a704ef13' + U,
  bebGuarana: 'https://images.unsplash.com/photo-1629203851122-3726ecdf080e' + U,
  bebSuco: 'https://images.unsplash.com/photo-1600271886742-f049cd451bba' + U
};

const produtos = [];

// --- HAMBURGUERES TRADICIONAIS (16) ---
const trad = [
  ['Hamburguer', 13.99, 'P\u00e3o, fil\u00e9 56g, alface, tomate, milho e batata palha', IMG.burger1],
  ['X-Burguer', 13.99, 'P\u00e3o, fil\u00e9 56g, mussarela, alface, tomate, milho e batata palha', IMG.burger2],
  ['X-Egg', 15.99, 'P\u00e3o, fil\u00e9 56g, ovo, alface, tomate, milho e batata palha', IMG.burger3],
  ['X-Egg-Burguer', 17.99, 'P\u00e3o, fil\u00e9 56g, ovo, mussarela, alface, tomate, milho e batata palha', IMG.burger4],
  ['X-Salada', 17.99, 'P\u00e3o, fil\u00e9 56g, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger5],
  ['X-Salada-Egg', 18.99, 'P\u00e3o, fil\u00e9 56g, ovo, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger6],
  ['X-Frango', 21.99, 'P\u00e3o, fil\u00e9 56g, frango desfiado, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger7],
  ['X-Bacon', 21.99, 'P\u00e3o, fil\u00e9 56g, bacon, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger8],
  ['X-Calabresa', 21.99, 'P\u00e3o, fil\u00e9 56g, calabresa, mussarela, alface, tomate, milho e batata palha', IMG.burger1],
  ['X-Egg-Bacon', 23.99, 'P\u00e3o, fil\u00e9 56g, ovo, bacon, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger2],
  ['X-Catupiry', 24.99, 'P\u00e3o, fil\u00e9 56g, frango desfiado, catupiry, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger3],
  ['X-Cheddar', 24.99, 'P\u00e3o, fil\u00e9 56g, bacon, cheddar cremoso, alface, tomate, milho e batata palha', IMG.burger4],
  ['X-Gulos\u00e3o', 28.99, 'P\u00e3o, 2 fil\u00e9s 56g, frango desfiado, catupiry, bacon, presunto, mussarela, alface, tomate, milho e batata palha', IMG.burger5],
  ['X-Tudo', 31.99, 'P\u00e3o, fil\u00e9 56g, presunto, mussarela, calabresa, frango, catupiry, bacon, ovo, alface, tomate, milho e batata palha', IMG.burger6],
  ['X-Tud\u00e3o', 34.99, 'P\u00e3o, 2 fil\u00e9s 56g, presunto, mussarela, calabresa, frango, catupiry, bacon, 2 ovos, alface, tomate, milho e batata palha', IMG.burger7],
  ['X-Monstro', 39.99, 'P\u00e3o, 3 fil\u00e9s 56g, presunto, mussarela, calabresa, frango, catupiry, bacon, 3 ovos, alface, tomate, milho e batata palha', IMG.burger8]
];
for (const [nome, preco, desc, img] of trad) {
  produtos.push({ nome, preco, desc, img, cat: 'Hamb\u00fargueres Tradicionais', estoque: 50 });
}

// --- HAMBURGUERES ARTESANAIS (11) ---
const art = [
  ['Cl\u00e1ssico', 22.99, 'P\u00e3o brioche, molho da casa, blend 90/10, hamb\u00farguer 120g, queijo cheddar, cebola caramelizada e maionese de bacon', IMG.burger1],
  ['American Burguer', 22.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, queijo cheddar, alface, tomate, cebola roxa e maionese de bacon', IMG.burger2],
  ['Onion Burguer', 24.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, queijo cheddar, 2 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger3],
  ['American Bacon', 27.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, queijo cheddar, muito bacon, alface, tomate, cebola roxa e maionese de bacon', IMG.burger4],
  ['Burguer Canastra', 34.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 150g, queijo cheddar, cebola caramelizada e maionese de bacon', IMG.burger5],
  ['Catupir\u00e3o 1.0', 29.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, catupiry, cheddar cremoso, cebola caramelizada e maionese de bacon', IMG.burger6],
  ['Dois Bacon', 31.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, muito bacon, queijo cheddar, cebola caramelizada, 2 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger7],
  ['Insano Burguer', 34.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, queijo cheddar, muito bacon, 2 ovos, 2 fatias de queijo mu\u00e7arela, cebola caramelizada, 3 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger8],
  ['Catupir\u00e3o 2.0', 39.99, 'P\u00e3o brioche, molho da casa, 2 hamb\u00fargueres 120g, catupiry, cheddar cremoso, 2 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger1],
  ['Double Bacon', 39.99, 'P\u00e3o brioche, molho da casa, 2 hamb\u00fargueres 120g, muito bacon, queijo cheddar, cebola caramelizada, 2 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger2],
  ['Soberano Burguer', 41.99, 'P\u00e3o brioche, molho da casa, hamb\u00farguer 120g, catupiry, cheddar cremoso, muito bacon, 2 an\u00e9is de cebola empanados e maionese de bacon', IMG.burger3]
];
for (const [nome, preco, desc, img] of art) {
  produtos.push({ nome, preco, desc, img, cat: 'Hamb\u00fargueres Artesanais', estoque: 50 });
}

// --- HOT DOG (9) ---
const hd = [
  ['Hot Dog 1 Salsicha', 11.99, 'P\u00e3o, 1 salsicha, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog1],
  ['Hot Dog 2 Salsichas', 13.99, 'P\u00e3o, 2 salsichas, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog2],
  ['Hot Dog 3 Salsichas', 14.99, 'P\u00e3o, 3 salsichas, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog3],
  ['Hot Dog Frango', 14.99, 'P\u00e3o, frango desfiado, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog1],
  ['Hot Dog 1 Salsicha + Frango', 16.99, 'P\u00e3o, 1 salsicha, frango desfiado, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog2],
  ['Hot Dog 2 Salsichas + Frango', 18.99, 'P\u00e3o, 2 salsichas, frango desfiado, molho de pimenta, milho, azeitona, or\u00e9gano, ketchup, mostarda, batata palha e queijo ralado', IMG.hotdog3],
  ['Hot Dog Catupiry', 21.99, 'P\u00e3o, salsicha, molho de pimenta, milho, catupiry cremoso, batata palha e queijo ralado', IMG.hotdog1],
  ['Hot Dog Cheddar', 21.99, 'P\u00e3o, salsicha, molho de pimenta, milho, cheddar cremoso, batata palha e queijo ralado', IMG.hotdog2],
  ['Hot Dog Completo', 25.99, 'P\u00e3o, 2 salsichas, molho de pimenta, milho, catupiry cremoso, cheddar cremoso, bacon, batata palha e queijo ralado', IMG.hotdog3]
];
for (const [nome, preco, desc, img] of hd) {
  produtos.push({ nome, preco, desc, img, cat: 'Hot Dog', estoque: 50 });
}

// --- PIZZAS SALGADAS (18 = 9 sabores x 2 tamanhos) ---
const pizzasSalgadas = [
  ['Mussarela', 'Molho artesanal, muito de mussarela, tomate, azeitona e or\u00e9gano', IMG.pizza1],
  ['Mista', 'Molho artesanal, muito de mussarela, presunto, tomate, azeitona e or\u00e9gano', IMG.pizza2],
  ['Portuguesa', 'Molho artesanal, muito de mussarela, presunto, ovos cozidos, cebola, azeitona e or\u00e9gano', IMG.pizza3],
  ['Frango com Catupiry', 'Molho artesanal, muito de mussarela, frango desfiado, catupiry, azeitona e or\u00e9gano', IMG.pizza4],
  ['Frango com Cheddar', 'Molho artesanal, muito de mussarela, frango desfiado, cheddar, azeitona e or\u00e9gano', IMG.pizza5],
  ['Bacon', 'Molho artesanal, muito de mussarela, muito bacon, azeitona e or\u00e9gano', IMG.pizza1],
  ['Calabresa', 'Molho artesanal, muito de mussarela, calabresa, cebola, azeitona e or\u00e9gano', IMG.pizza2],
  ['Quatro Queijos', 'Molho artesanal, muito de mussarela, mu\u00e7arela, catupiry, provolone, cheddar, or\u00e9gano', IMG.pizza3],
  ['Moda', 'Molho artesanal, muito de mussarela, calabresa, bacon, frango desfiado, catupiry, milho, azeitona e or\u00e9gano', IMG.pizza4]
];
for (const [sabor, desc, img] of pizzasSalgadas) {
  produtos.push({ nome: 'Pizza Grande - ' + sabor, preco: 54.99, desc: 'Tamanho 30cm (8 fatias). ' + desc, img, cat: 'Pizzas Salgadas', estoque: 50 });
  produtos.push({ nome: 'Pizza Fam\u00edlia - ' + sabor, preco: 64.99, desc: 'Tamanho 35cm (12 fatias). ' + desc, img, cat: 'Pizzas Salgadas', estoque: 50 });
}

// --- PIZZAS DOCES (16 = 8 sabores x 2 tamanhos) ---
const pizzasDoces = [
  ['Chocolate', 'Chocolate ao leite cremoso', IMG.pizzaDoce1],
  ['MMS', 'Chocolate com confetes M&M', IMG.pizzaDoce2],
  ['Prest\u00edgio', 'Chocolate com coco e leite condensado', IMG.pizzaDoce1],
  ['Confete', 'Chocolate com confetes coloridos', IMG.pizzaDoce2],
  ['Fini', 'Chocolate com doces Fini', IMG.pizzaDoce1],
  ['Romeu e Julieta', 'Mussarela com goiabada', IMG.pizzaDoce2],
  ['Banana', 'Banana com a\u00e7\u00facar e canela', IMG.pizzaDoce1],
  ['Abacaxi com Coco', 'Abacaxi, coco e leite condensado', IMG.pizzaDoce2]
];
for (const [sabor, desc, img] of pizzasDoces) {
  produtos.push({ nome: 'Pizza Doce Grande - ' + sabor, preco: 54.99, desc: 'Tamanho 30cm (8 fatias). ' + desc, img, cat: 'Pizzas Doces', estoque: 30 });
  produtos.push({ nome: 'Pizza Doce Fam\u00edlia - ' + sabor, preco: 64.99, desc: 'Tamanho 35cm (12 fatias). ' + desc, img, cat: 'Pizzas Doces', estoque: 30 });
}

// --- PASTEIS (9) ---
const pasteis = [
  ['Pastel de Queijo', 15.99, 'Pastel gigante 20cm com muito queijo derretido', IMG.pastel1],
  ['Pastel de Presunto e Queijo', 15.99, 'Pastel gigante 20cm com presunto e queijo', IMG.pastel2],
  ['Pastel de Carne Mo\u00edda', 18.99, 'Pastel gigante 20cm com carne mo\u00edda temperada', IMG.pastel1],
  ['Pastel de Carne Mo\u00edda com Queijo', 18.99, 'Pastel gigante 20cm com carne mo\u00edda e queijo', IMG.pastel2],
  ['Pastel de Frango com Catupiry', 19.99, 'Pastel gigante 20cm com frango desfiado e catupiry', IMG.pastel1],
  ['Pastel de Frango com Cheddar', 19.99, 'Pastel gigante 20cm com frango desfiado e cheddar', IMG.pastel2],
  ['Pastel de Frango, Catupiry e Bacon', 21.99, 'Pastel gigante 20cm com frango, catupiry e bacon', IMG.pastel1],
  ['Pastel de Frango, Cheddar e Bacon', 21.99, 'Pastel gigante 20cm com frango, cheddar e bacon', IMG.pastel2],
  ['Pastel Com Tudo Dentro', 24.99, 'Pastel gigante 20cm com carne mo\u00edda, queijo, frango, catupiry, calabresa, bacon, cheddar, or\u00e9gano, milho e azeitona', IMG.pastel1]
];
for (const [nome, preco, desc, img] of pasteis) {
  produtos.push({ nome, preco, desc, img, cat: 'Past\u00e9is', estoque: 40 });
}

// --- MACARRAO NA CHAPA (2) ---
produtos.push({ nome: 'Macarr\u00e3o na Chapa Pequeno (500g)', preco: 19.99, desc: 'Macarr\u00e3o na chapa com bacon, calabresa, milho, mistura, presunto, ovo, azeitona, or\u00e9gano e mu\u00e7arela', img: IMG.macarrao1, cat: 'Macarr\u00e3o na Chapa', estoque: 30 });
produtos.push({ nome: 'Macarr\u00e3o na Chapa Grande (1kg)', preco: 24.99, desc: 'Macarr\u00e3o na chapa com bacon, calabresa, milho, mistura, presunto, ovo, azeitona, or\u00e9gano e mu\u00e7arela', img: IMG.macarrao2, cat: 'Macarr\u00e3o na Chapa', estoque: 30 });

// --- PORCOES (6) ---
const porcoes = [
  ['Por\u00e7\u00e3o de Fritas 250g', 14.99, 'Batata frita crocante por\u00e7\u00e3o 250g', IMG.fritas1],
  ['Por\u00e7\u00e3o de Fritas com Queijo 250g', 17.99, 'Batata frita coberta com queijo derretido', IMG.fritas2],
  ['Por\u00e7\u00e3o de Fritas com Cheddar e Bacon 250g', 24.99, 'Batata frita com cheddar cremoso e bacon crocante', IMG.fritas3],
  ['Por\u00e7\u00e3o de Fritas com Catupiry e Bacon 250g', 24.99, 'Batata frita com catupiry e bacon crocante', IMG.fritas2],
  ['Por\u00e7\u00e3o na Caixa 30cm', 69.99, 'Fritas com cheddar e bacon, nuggets de frango empanado, batata frita e calabresa acebolada', IMG.caixa1],
  ['Por\u00e7\u00e3o na Caixa 35cm', 79.99, 'Fritas com cheddar e bacon, nuggets de frango empanado, bolinha de queijo, batata frita e calabresa acebolada', IMG.caixa1]
];
for (const [nome, preco, desc, img] of porcoes) {
  produtos.push({ nome, preco, desc, img, cat: 'Por\u00e7\u00f5es', estoque: 40 });
}

// --- SOBREMESAS (15 - do cardapio online) ---
const sobremesas = [
  ['Copo da Felicidade (Ninho com Nutella)', 24.99, 'Copo cremoso de ninho com nutella e complementos especiais', IMG.sobCopo],
  ['Bolo Nuvem Morango e Suspiro', 21.99, 'Bolo nuvem fofinho com morango e suspiro', IMG.sobBolo],
  ['Bolo Nuvem Tradicional', 21.99, 'Bolo nuvem fofinho tradicional', IMG.sobBolo],
  ['Bolo Vulc\u00e3o Grande Chocolatudo', 39.99, 'Bolo vulc\u00e3o tamanho grande com muito chocolate cremoso', IMG.sobVulcao],
  ['Bolo Vulc\u00e3o Grande Ferrero', 39.99, 'Bolo vulc\u00e3o tamanho grande com Ferrero Rocher', IMG.sobVulcao],
  ['Bolo Vulc\u00e3o Pequeno Chocolatudo', 24.99, 'Bolo vulc\u00e3o tamanho pequeno com muito chocolate cremoso', IMG.sobVulcao],
  ['Bolo Vulc\u00e3o Pequeno Ferrero', 24.99, 'Bolo vulc\u00e3o tamanho pequeno com Ferrero Rocher', IMG.sobVulcao],
  ['Brownie Recheado Ferrero Rocher', 13.99, 'Brownie recheado com chocolate e Ferrero Rocher', IMG.sobBrownie],
  ['Brownie Recheado Ninho com Nutella', 13.99, 'Brownie recheado com ninho e nutella', IMG.sobBrownie],
  ['Caixa 4 Docinhos', 12.00, 'Caixa com 4 docinhos variados', IMG.sobDocinho],
  ['Cone Trufado (Ferrero, KitKat, Ninho com Nutella, Ouro Branco)', 21.99, 'Cone trufado com recheio \u00e0 sua escolha: Ferrero, KitKat, Ninho com Nutella ou Ouro Branco', IMG.sobCone],
  ['Bolo de Pote (Laka com Meio Amargo, Chocolate)', 19.99, 'Bolo de pote com Laka e meio amargo ou chocolate', IMG.sobPote],
  ['Pav\u00ea Laka com Bis 250ml', 19.99, 'Pav\u00ea cremoso com Laka e Bis 250ml', IMG.sobPave],
  ['Bombom Aberto de Uva', 17.99, 'Bombom aberto recheado com uva', IMG.sobBombom],
  ['Copo Ninho Duplo (Geleia de Morango)', 17.99, 'Copo duplo de ninho com geleia de morango', IMG.sobCopo]
];
for (const [nome, preco, desc, img] of sobremesas) {
  produtos.push({ nome, preco, desc, img, cat: 'Sobremesas', estoque: 30 });
}

// --- ACAI (5 - do impresso) ---
const acais = [
  ['A\u00e7a\u00ed 220ml', 10.00, 'A\u00e7a\u00ed cremoso 220ml com 2 complementos \u00e0 sua escolha. Caldas gr\u00e1tis: morango, chocolate, leite condensado, menta, tutti frutti, caramelo. Frutas gr\u00e1tis: morango, banana, uva verde.', IMG.acai1],
  ['A\u00e7a\u00ed 330ml', 12.00, 'A\u00e7a\u00ed cremoso 330ml com 2 complementos \u00e0 sua escolha. Caldas gr\u00e1tis: morango, chocolate, leite condensado, menta, tutti frutti, caramelo. Frutas gr\u00e1tis: morango, banana, uva verde.', IMG.acai1],
  ['A\u00e7a\u00ed 440ml', 16.00, 'A\u00e7a\u00ed cremoso 440ml com 3 complementos \u00e0 sua escolha. Caldas gr\u00e1tis: morango, chocolate, leite condensado, menta, tutti frutti, caramelo. Frutas gr\u00e1tis: morango, banana, uva verde.', IMG.acai2],
  ['A\u00e7a\u00ed 550ml', 20.00, 'A\u00e7a\u00ed cremoso 550ml com 3 complementos \u00e0 sua escolha. Caldas gr\u00e1tis: morango, chocolate, leite condensado, menta, tutti frutti, caramelo. Frutas gr\u00e1tis: morango, banana, uva verde.', IMG.acai2],
  ['A\u00e7a\u00ed 770ml', 26.00, 'A\u00e7a\u00ed cremoso 770ml com 4 complementos \u00e0 sua escolha. Caldas gr\u00e1tis: morango, chocolate, leite condensado, menta, tutti frutti, caramelo. Frutas gr\u00e1tis: morango, banana, uva verde.', IMG.acai1]
];
for (const [nome, preco, desc, img] of acais) {
  produtos.push({ nome, preco, desc, img, cat: 'A\u00e7a\u00ed', estoque: 100 });
}

// --- BEBIDAS (8 - do cardapio online) ---
const bebidas = [
  ['\u00c1gua Mineral sem G\u00e1s 500ml', 4.00, '\u00c1gua mineral sem g\u00e1s 500ml', IMG.bebAgua],
  ['\u00c1gua Mineral com G\u00e1s 500ml', 5.00, '\u00c1gua mineral com g\u00e1s 500ml', IMG.bebAguaGas],
  ['Refrigerante Lata 200ml', 4.00, 'Refrigerante lata 200ml (Coca-Cola, Fanta, Sprite)', IMG.bebRefri],
  ['Refrigerante Lata 350ml', 7.00, 'Refrigerante lata 350ml (Coca-Cola, Fanta, Sprite)', IMG.bebRefri],
  ['Dell Vale Lata', 7.00, 'Suco Dell Vale lata', IMG.bebSuco],
  ['Coca-Cola 600ml', 9.00, 'Refrigerante Coca-Cola 600ml', IMG.bebCoca],
  ['Guaran\u00e1 Ant\u00e1rctica 1L', 10.00, 'Refrigerante Guaran\u00e1 Ant\u00e1rctica 1L', IMG.bebGuarana],
  ['Coca-Cola 2L', 16.00, 'Refrigerante Coca-Cola 2L', IMG.bebCoca]
];
for (const [nome, preco, desc, img] of bebidas) {
  produtos.push({ nome, preco, desc, img, cat: 'Bebidas', estoque: 100 });
}

// --- COMBOS (4) ---
const combos = [
  ['Combo Tradicional - Refri 200ml + Fritas', 11.99, 'Refrigerante 200ml + por\u00e7\u00e3o de fritas', IMG.fritas1],
  ['Combo Tradicional - Refri 600ml + Fritas', 14.99, 'Refrigerante 600ml + por\u00e7\u00e3o de fritas', IMG.fritas2],
  ['Combo Artesanal - Refri 200ml + Fritas', 11.99, 'Refrigerante 200ml + por\u00e7\u00e3o de fritas', IMG.fritas1],
  ['Combo Artesanal - Refri 350ml + Fritas', 14.99, 'Refrigerante 350ml + por\u00e7\u00e3o de fritas', IMG.fritas2]
];
for (const [nome, preco, desc, img] of combos) {
  produtos.push({ nome, preco, desc, img, cat: 'Combos', estoque: 50 });
}

// ============================================================
// INSERIR
// ============================================================
const stmt = db.prepare('INSERT INTO products (nome, descricao, preco, categoria_id, imagem_url, estoque, ativo) VALUES (?, ?, ?, ?, ?, ?, 1)');
for (const p of produtos) {
  stmt.run(p.nome, p.desc, p.preco, catIds[p.cat], p.img, p.estoque);
}
console.log('');
console.log('OK  ' + produtos.length + ' produtos inseridos');

// ============================================================
// CONFIGURACOES
// ============================================================
const settings = {
  nome_loja: 'Doce Gula Gourmet',
  endereco_loja: 'Unidade Pinheiros: Rua Das Rosas Lote 05 Q 22 - Bela Vista, Fazenda Rio Grande/PR | Unidade Centro: Rua Sete de Setembro, 1100 - Centro',
  whatsapp_loja: '5532999154111',
  tempo_entrega_min: '45',
  tempo_retirada_min: '20'
};
const stmtSet = db.prepare('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)');
for (const [k, v] of Object.entries(settings)) stmtSet.run(k, v);
console.log('OK  Configuracoes da loja atualizadas');

// Zonas de entrega
const zonas = [
  ['Centro', 5, 0],
  ['Bela Vista', 6, 5],
  ['Pinheiros', 7, 10],
  ['Eldorado', 8, 15],
  ['Outros bairros', 10, 20]
];
db.prepare('DELETE FROM delivery_zones').run();
for (const [b, t, te] of zonas) {
  db.prepare('INSERT INTO delivery_zones (bairro, taxa, tempo_extra_min, ativo) VALUES (?, ?, ?, 1)').run(b, t, te);
}
console.log('OK  ' + zonas.length + ' zonas de entrega criadas');

// ============================================================
// RESUMO
// ============================================================
console.log('');
console.log('Resumo por categoria:');
const dist = db.prepare('SELECT c.nome, COUNT(*) as total FROM products p JOIN categories c ON c.id = p.categoria_id GROUP BY c.nome ORDER BY c.ordem').all();
let total = 0;
for (const d of dist) {
  console.log('  ' + d.nome + ': ' + d.total);
  total += d.total;
}
console.log('');
console.log('TOTAL: ' + total + ' produtos');
console.log('');
console.log('Pronto! Abra http://localhost:3000 com Ctrl+Shift+R');
'@

$scriptsDir = Join-Path (Get-Location) "scripts"
if (-not (Test-Path $scriptsDir)) { New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null }
Write-File "scripts\seed-cardapio-real.js" $js
Write-Host "OK  scripts/seed-cardapio-real.js atualizado" -ForegroundColor Green
Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "Rode agora:" -ForegroundColor Yellow
Write-Host "  npm run seed:cardapio" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Cyan