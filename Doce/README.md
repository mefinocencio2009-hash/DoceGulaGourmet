# Doce Gula

Loja de lanches e doces - site completo com area do cliente e painel administrativo.

## Stack
- Node.js + Express
- SQLite (better-sqlite3)
- JWT + scrypt + refresh token
- Helmet + rate limit
- Chart.js (dashboard admin)

## Como rodar
 npm install
npm run seed:admin
npm run dev


Acesse: http://localhost:3000
Admin: http://localhost:3000/admin/login.html

## ANTES DE COLOCAR EM PRODUCAO

### 1. Trocar a senha do admin
Faca login como admin, va em "Minha conta" no painel e altere a senha.
A senha padrao e `admin123` e NAO deve ir pra producao.

### 2. Gerar JWT_SECRET novo
Rode no terminal:
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"

Cole o resultado no `.env` do servidor de producao em `JWT_SECRET`.
Nunca commite o `.env` no git.

### 3. Configurar variaveis de ambiente na hospedagem
- `NODE_ENV=production`
- `JWT_SECRET=<novo secret>`
- `PORT=3000`
- `DB_PATH=./database/docegula.db`
- `TAXA_ENTREGA=5`

### 4. Configurar WhatsApp e Pix reais
- `public/js/whatsapp.js`: trocar `5511999999999` pelo numero da loja
- `public/js/checkout.js`: configurar chave Pix (quando integrar gateway)

## Scripts
- `npm run dev` - servidor com auto-reload
- `npm start` - producao
- `npm run db:reset` - apaga o banco (sera recriado ao subir)
- `npm run seed:admin` - cria o admin padrao
- `npm test` - testes automatizados (Playwright)