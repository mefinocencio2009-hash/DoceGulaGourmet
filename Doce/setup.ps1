# setup.ps1 — Cria todos os arquivos da Etapa 1 da Doce Gula
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 64
$rng.GetBytes($bytes)
$jwtSecret = ([System.BitConverter]::ToString($bytes) -replace '-','').ToLower()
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
    "db:reset": "node -e \"const fs=require('fs');const p='database/docegula.db';if(fs.existsSync(p))fs.unlinkSync(p);console.log('Banco apagado. Ele sera recriado ao subir o servidor.');\""
  },
  "keywords": ["lanches", "doces", "delivery"],
  "author": "Doce Gula",
  "license": "ISC"
}
'@

New-File ".env" @"
PORT=3000
NODE_ENV=development
JWT_SECRET=$jwtSecret
JWT_EXPIRES_IN=15m
REFRESH_TOKEN_EXPIRES_IN=7d
DB_PATH=./database/docegula.db
"@

New-File ".env.example" @'
PORT=3000
NODE_ENV=development
JWT_SECRET=
JWT_EXPIRES_IN=15m
REFRESH_TOKEN_EXPIRES_IN=7d
DB_PATH=./database/docegula.db
'@

New-File ".gitignore" @'
node_modules/
.env
database/*.db
database/*.db-shm
database/*.db-wal
public/img/uploads/
.DS_Store
*.log
'@

New-File "database/schema.sql" @'
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  telefone TEXT,
  senha_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'cliente' CHECK(role IN ('cliente', 'admin')),
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS addresses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  rua TEXT NOT NULL,
  numero TEXT NOT NULL,
  bairro TEXT NOT NULL,
  cidade TEXT NOT NULL,
  cep TEXT NOT NULL,
  complemento TEXT,
  padrao INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL UNIQUE,
  ordem INTEGER NOT NULL DEFAULT 0,
  ativo INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nome TEXT NOT NULL,
  descricao TEXT,
  preco REAL NOT NULL CHECK(preco >= 0),
  categoria_id INTEGER,
  imagem_url TEXT,
  estoque INTEGER NOT NULL DEFAULT 0 CHECK(estoque >= 0),
  ativo INTEGER NOT NULL DEFAULT 1,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (categoria_id) REFERENCES categories(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  cliente_id INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'PENDENTE'
    CHECK(status IN ('PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO')),
  total REAL NOT NULL DEFAULT 0,
  taxa_entrega REAL NOT NULL DEFAULT 0,
  desconto REAL NOT NULL DEFAULT 0,
  forma_pagamento TEXT NOT NULL CHECK(forma_pagamento IN ('pix','dinheiro','cartao_entrega')),
  tipo_entrega TEXT NOT NULL DEFAULT 'entrega' CHECK(tipo_entrega IN ('entrega','retirada')),
  endereco_rua TEXT,
  endereco_numero TEXT,
  endereco_bairro TEXT,
  endereco_cidade TEXT,
  endereco_cep TEXT,
  endereco_complemento TEXT,
  observacao TEXT,
  criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (cliente_id) REFERENCES users(id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pedido_id INTEGER NOT NULL,
  produto_id INTEGER,
  produto_nome TEXT NOT NULL,
  preco_unitario REAL NOT NULL,
  quantidade INTEGER NOT NULL CHECK(quantidade > 0),
  subtotal REAL NOT NULL,
  observacao TEXT,
  FOREIGN KEY (pedido_id) REFERENCES orders(id) ON DELETE CASCADE,
  FOREIGN KEY (produto_id) REFERENCES products(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS coupons (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  codigo TEXT NOT NULL UNIQUE,
  tipo TEXT NOT NULL CHECK(tipo IN ('percentual','fixo')),
  valor REAL NOT NULL CHECK(valor > 0),
  minimo_compra REAL NOT NULL DEFAULT 0,
  validade DATETIME,
  usos_maximos INTEGER,
  usos_atuais INTEGER NOT NULL DEFAULT 0,
  ativo INTEGER NOT NULL DEFAULT 1
);

CREATE INDEX IF NOT EXISTS idx_products_categoria ON products(categoria_id);
CREATE INDEX IF NOT EXISTS idx_orders_cliente ON orders(cliente_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_criado ON orders(criado_em);
CREATE INDEX IF NOT EXISTS idx_order_items_pedido ON order_items(pedido_id);
'@

New-File "src/config/db.js" @'
import Database from 'better-sqlite3';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import 'dotenv/config';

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

console.log(`SQLite conectado em: ${dbPath}`);

export default db;
'@

New-File "src/middleware/rateLimit.js" @'
import rateLimit from 'express-rate-limit';

export const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 300,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  message: { erro: 'Muitas requisicoes. Tente novamente em alguns minutos.' }
});

export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 10,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  message: { erro: 'Muitas tentativas. Aguarde 15 minutos.' }
});
'@

New-File "src/middleware/errorHandler.js" @'
export function notFound(req, res) {
  res.status(404).json({ erro: 'Rota nao encontrada' });
}

export function errorHandler(err, req, res, next) {
  console.error('Erro:', err);
  const status = err.status || 500;
  const mensagem = process.env.NODE_ENV === 'production'
    ? 'Erro interno do servidor'
    : err.message;
  res.status(status).json({ erro: mensagem });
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

New-File "public/index.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Doce Gula - Lanches e Doces</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
</head>
<body>
  <main class="hero">
    <span class="badge">Artesanal</span>
    <h1>Doce Gula</h1>
    <p>Bateu a gula? A gente resolve.</p>
    <div class="actions">
      <a href="#" class="btn-primario">Ver cardapio</a>
      <a href="/api/health" class="btn-secundario">Testar API</a>
    </div>
    <small>Em construcao - Etapa 1 concluida</small>
  </main>
</body>
</html>
'@

New-File "public/css/style.css" @'
:root {
  --primaria: #C9184A;
  --primaria-escura: #8B0F33;
  --secundaria: #E8892F;
  --acento: #FFC43D;
  --fundo: #FFF7EF;
  --texto: #2E1A16;
  --texto-secundario: #8A6F68;
}

* { box-sizing: border-box; margin: 0; padding: 0; }

body {
  font-family: Inter, system-ui, sans-serif;
  background: var(--fundo);
  color: var(--texto);
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 2rem;
}

.hero { text-align: center; max-width: 560px; }

.badge {
  display: inline-block;
  background: var(--acento);
  color: var(--texto);
  font-size: 0.75rem;
  font-weight: 600;
  padding: 0.35rem 0.9rem;
  border-radius: 999px;
  letter-spacing: 0.05em;
  text-transform: uppercase;
  margin-bottom: 1.5rem;
}

h1 {
  font-family: Fraunces, serif;
  font-size: clamp(2.5rem, 8vw, 4.5rem);
  font-weight: 900;
  color: var(--primaria);
  line-height: 1;
  margin-bottom: 0.75rem;
}

p { font-size: 1.15rem; color: var(--texto-secundario); margin-bottom: 2rem; }

.actions {
  display: flex;
  gap: 1rem;
  justify-content: center;
  flex-wrap: wrap;
  margin-bottom: 2rem;
}

.btn-primario, .btn-secundario {
  display: inline-block;
  padding: 0.85rem 1.75rem;
  border-radius: 999px;
  font-weight: 600;
  font-size: 0.95rem;
  text-decoration: none;
  transition: transform 0.15s ease, background 0.15s ease;
}

.btn-primario { background: var(--primaria); color: white; }
.btn-primario:hover { background: var(--primaria-escura); transform: translateY(-2px); }

.btn-secundario { border: 2px solid var(--primaria); color: var(--primaria); }
.btn-secundario:hover { background: var(--primaria); color: white; }

small { color: var(--texto-secundario); font-size: 0.85rem; }
'@

New-File "README.md" @'
# Doce Gula

Loja de lanches e doces - site completo com area do cliente e painel administrativo.

## Stack
- Node.js + Express
- SQLite (better-sqlite3)
- JWT + scrypt
- Helmet + rate limit
- Chart.js (etapa futura)

## Como rodar

npm install
npm run dev

Acesse: http://localhost:3000

## Scripts
- npm run dev - servidor com auto-reload
- npm start - producao
- npm run db:reset - apaga o banco (sera recriado ao subir)
'@

Write-Host ""
Write-Host "Pronto! Todos os arquivos foram criados." -ForegroundColor Cyan
Write-Host "Agora rode: npm install" -ForegroundColor Yellow