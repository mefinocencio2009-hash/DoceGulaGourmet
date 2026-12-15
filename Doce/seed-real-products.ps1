# seed-real-products.ps1 - Limpa tudo e cria catalogo real com fotos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$jsContent = @'
import 'dotenv/config';
import db from '../src/config/db.js';

console.log('');
console.log('=== Limpando dados antigos ===');

const tx = db.transaction(() => {
  db.prepare('DELETE FROM order_items').run();
  db.prepare('DELETE FROM orders').run();
  db.prepare('DELETE FROM loyalty_rewards').run();
  db.prepare('DELETE FROM products').run();
  db.prepare('DELETE FROM categories').run();
  db.prepare('DELETE FROM coupons').run();
  db.prepare('DELETE FROM delivery_zones').run();
});
tx();
console.log('OK  produtos, categorias, pedidos, cupons e zonas limpos');

console.log('');
console.log('=== Criando categorias ===');

const cats = [
  { nome: 'Lanches', ordem: 1 },
  { nome: 'Doces', ordem: 2 },
  { nome: 'Bebidas', ordem: 3 },
  { nome: 'Combos', ordem: 4 }
];

const catIds = {};
for (const c of cats) {
  const info = db.prepare('INSERT INTO categories (nome, ordem, ativo) VALUES (?, ?, 1)').run(c.nome, c.ordem);
  catIds[c.nome] = info.lastInsertRowid;
  console.log('  OK  ' + c.nome);
}

console.log('');
console.log('=== Criando produtos com fotos ===');

const U = '?auto=format&fit=crop&w=600&q=80';

const produtos = [
  { nome: 'X-Burger Cl\u00e1ssico', desc: 'P\u00e3o brioche, hamb\u00farguer 180g, queijo cheddar, alface, tomate e maionese da casa', preco: 28.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd' + U, estoque: 30 },
  { nome: 'X-Bacon', desc: 'P\u00e3o brioche, hamb\u00farguer 180g, muito bacon crocante, queijo cheddar e maionese', preco: 32.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1571091718767-18b5b1457add' + U, estoque: 30 },
  { nome: 'X-Salada', desc: 'P\u00e3o brioche, hamb\u00farguer 150g, alface, tomate, cebola e maionese', preco: 26.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1550547660-d9450f859349' + U, estoque: 30 },
  { nome: 'X-Tudo', desc: 'P\u00e3o brioche, hamb\u00farguer 180g, bacon, ovo, presunto, queijo, alface e tomate', preco: 36.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1586190848861-99aa4a171e90' + U, estoque: 30 },
  { nome: 'X-Egg', desc: 'P\u00e3o brioche, hamb\u00farguer 180g, ovo frito, queijo cheddar e maionese', preco: 30.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1553979459-d2229ba7433b' + U, estoque: 30 },
  { nome: 'Hot Dog Completo', desc: 'P\u00e3o de hot dog, salsicha, batata palha, milho, ervilha, cebola e molhos', preco: 18.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1612392062631-94dd858cba88' + U, estoque: 30 },
  { nome: 'Misto Quente', desc: 'P\u00e3o de forma, presunto, queijo mussarela e or\u00e9gano', preco: 14.90, cat: 'Lanches', img: 'https://images.unsplash.com/photo-1528735602780-2552fd46c7af' + U, estoque: 30 },
  { nome: 'Brownie Recheado', desc: 'Brownie com recheio cremoso de chocolate e nozes', preco: 14.50, cat: 'Doces', img: 'https://images.unsplash.com/photo-1606313564200-e75d5e30476c' + U, estoque: 20 },
  { nome: 'Bolo de Chocolate', desc: 'Fatia generosa de bolo de chocolate com cobertura cremosa', preco: 12.90, cat: 'Doces', img: 'https://images.unsplash.com/photo-1578985545062-69928b1d9587' + U, estoque: 15 },
  { nome: 'Pudim de Leite', desc: 'Pudim cremoso de leite condensado com calda de caramelo', preco: 10.90, cat: 'Doces', img: 'https://images.unsplash.com/photo-1551024506-0bccd828d307' + U, estoque: 20 },
  { nome: 'Brigadeiro Gourmet', desc: 'Brigadeiro artesanal feito com chocolate belga', preco: 4.50, cat: 'Doces', img: 'https://images.unsplash.com/photo-1511381939415-e44015466834' + U, estoque: 50 },
  { nome: 'Cookie Americano', desc: 'Cookie crocante com gotas de chocolate meio amargo', preco: 8.90, cat: 'Doces', img: 'https://images.unsplash.com/photo-1499636136210-6f4ee915583e' + U, estoque: 30 },
  { nome: 'Cheesecake de Frutas Vermelhas', desc: 'Fatia de cheesecake cremoso com calda de frutas vermelhas', preco: 18.90, cat: 'Doces', img: 'https://images.unsplash.com/photo-1524351199678-941a58a3df50' + U, estoque: 15 },
  { nome: 'Petit Gateau', desc: 'Bolo quente de chocolate com recheio derretido e sorvete de creme', preco: 22.90, cat: 'Doces', img: 'https://images.unsplash.com/photo-1624353365286-3f8d62daad51' + U, estoque: 15 },
  { nome: 'Coca-Cola Lata', desc: 'Refrigerante Coca-Cola 350ml', preco: 6.00, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1554866585-cd94860890b7' + U, estoque: 100 },
  { nome: 'Coca-Cola 600ml', desc: 'Refrigerante Coca-Cola 600ml', preco: 10.00, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1581636625402-29b2a704ef13' + U, estoque: 50 },
  { nome: 'Guaran\u00e1 Lata', desc: 'Refrigerante Guaran\u00e1 350ml', preco: 6.00, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1629203851122-3726ecdf080e' + U, estoque: 100 },
  { nome: 'Fanta Laranja Lata', desc: 'Refrigerante Fanta Laranja 350ml', preco: 6.00, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1624517452488-04869289c4ca' + U, estoque: 100 },
  { nome: '\u00c1gua Mineral', desc: '\u00c1gua mineral sem g\u00e1s 500ml', preco: 4.00, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1560023907-5f339617ea30' + U, estoque: 200 },
  { nome: 'Suco de Laranja Natural', desc: 'Suco natural feito na hora 400ml', preco: 9.90, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1544145945-f90425340c7e' + U, estoque: 30 },
  { nome: 'Milkshake de Chocolate', desc: 'Milkshake cremoso com sorvete de chocolate 400ml', preco: 16.90, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1572490122747-3968b75cc699' + U, estoque: 20 },
  { nome: 'Milkshake de Morango', desc: 'Milkshake cremoso com sorvete de morango 400ml', preco: 16.90, cat: 'Bebidas', img: 'https://images.unsplash.com/photo-1579954115545-a95591f28bfc' + U, estoque: 20 },
  { nome: 'Combo X-Burger', desc: 'X-Burger Cl\u00e1ssico + Batata Frita + Coca-Cola Lata', preco: 38.90, cat: 'Combos', img: 'https://images.unsplash.com/photo-1572802419224-296b0aeee0d9' + U, estoque: 20 },
  { nome: 'Combo Casal', desc: '2 X-Burgers + Batata Grande + 2 Refrigerantes', preco: 69.90, cat: 'Combos', img: 'https://images.unsplash.com/photo-1594212699903-ec8a3eca50f5' + U, estoque: 15 },
  { nome: 'Combo Doce', desc: 'Brownie Recheado + Milkshake de Chocolate', preco: 24.90, cat: 'Combos', img: 'https://images.unsplash.com/photo-1571877227200-a0d98ea607e9' + U, estoque: 20 }
];

for (const p of produtos) {
  db.prepare(
    'INSERT INTO products (nome, descricao, preco, categoria_id, imagem_url, estoque, ativo) VALUES (?, ?, ?, ?, ?, ?, 1)'
  ).run(p.nome, p.desc, p.preco, catIds[p.cat], p.img, p.estoque);
}
console.log('  OK  ' + produtos.length + ' produtos criados');

console.log('');
const dist = db.prepare('SELECT c.nome, COUNT(*) as total FROM products p JOIN categories c ON c.id = p.categoria_id GROUP BY c.nome').all();
for (const d of dist) console.log('  ' + d.nome + ': ' + d.total + ' produtos');

console.log('');
console.log('=== Zonas de entrega ===');
const zonas = [
  { bairro: 'Centro', taxa: 5, tempo: 0 },
  { bairro: 'Jardins', taxa: 8, tempo: 10 },
  { bairro: 'Vila Mariana', taxa: 10, tempo: 15 },
  { bairro: 'Itaim Bibi', taxa: 12, tempo: 20 }
];
for (const z of zonas) {
  db.prepare('INSERT INTO delivery_zones (bairro, taxa, tempo_extra_min, ativo) VALUES (?, ?, ?, 1)').run(z.bairro, z.taxa, z.tempo);
  console.log('  OK  ' + z.bairro + ' - R$ ' + z.taxa.toFixed(2).replace('.', ','));
}

console.log('');
console.log('=== Cupom demo ===');
db.prepare("INSERT INTO coupons (codigo, tipo, valor, minimo_compra, usos_maximos, ativo) VALUES ('BEMVINDO10', 'percentual', 10, 30, 100, 1)").run();
console.log('  OK  BEMVINDO10 (10% off, min R$ 30)');

console.log('');
console.log('=== RESUMO ===');
console.log('  Produtos:   ' + db.prepare('SELECT COUNT(*) as t FROM products').get().t);
console.log('  Categorias: ' + db.prepare('SELECT COUNT(*) as t FROM categories').get().t);
console.log('  Zonas:      ' + db.prepare('SELECT COUNT(*) as t FROM delivery_zones').get().t);
console.log('  Cupons:     ' + db.prepare('SELECT COUNT(*) as t FROM coupons').get().t);
console.log('');
console.log('Pronto! Abra http://localhost:3000 com Ctrl+Shift+R');
'@

$scriptsDir = Join-Path (Get-Location) "scripts"
if (-not (Test-Path $scriptsDir)) { New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null }
$seedPath = Join-Path (Get-Location) "scripts\seed-real.js"
[System.IO.File]::WriteAllText($seedPath, $jsContent, $utf8)
Write-Host "OK  scripts/seed-real.js" -ForegroundColor Green

$pkgPath = Join-Path (Get-Location) "package.json"
$pkg = [System.IO.File]::ReadAllText($pkgPath, [System.Text.Encoding]::UTF8)
if ($pkg -notmatch '"seed:real"') {
    $newline = [Environment]::NewLine
    $insert = $newline + '    "seed:real": "node scripts/seed-real.js",'
    $pkg = $pkg -replace '("scripts":\s*\{)', ('$1' + $insert)
    [System.IO.File]::WriteAllText($pkgPath, $pkg, $utf8)
    Write-Host "OK  package.json (seed:real)" -ForegroundColor Green
} else {
    Write-Host "OK  package.json (ja existe)" -ForegroundColor Green
}

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "Pronto! Agora rode:" -ForegroundColor Green
Write-Host "  npm run seed:real" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Cyan