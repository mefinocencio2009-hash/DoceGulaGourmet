import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Bairros (zonas de entrega)', () => {
  let token = null;
  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('GET /api/entregas/bairros e publico', async ({ request }) => {
    const r = await request.get('/api/entregas/bairros');
    expect(r.ok()).toBeTruthy();
    expect(Array.isArray((await r.json()).bairros)).toBeTruthy();
  });

  test('admin cria bairro', async ({ request }) => {
    const nome = 'Bairro Teste ' + Date.now();
    const r = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 8.5, tempo_extra_min: 10 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.bairro.taxa).toBe(8.5);
    expect(data.bairro.bairro).toBe(nome);
  });

  test('bairro duplicado retorna 409', async ({ request }) => {
    const nome = 'Dup ' + Date.now();
    await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 5 }
    });
    const r2 = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 8 }
    });
    expect(r2.status()).toBe(409);
  });

  test('validacao: bairro vazio retorna 400', async ({ request }) => {
    const r = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: '', taxa: 5 }
    });
    expect(r.status()).toBe(400);
  });

  test('rota admin sem token retorna 401', async ({ request }) => {
    const r = await request.get('/api/entregas/admin/todas');
    expect(r.status()).toBe(401);
  });
});

test.describe('Taxa por bairro no pedido', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;
  const nomeBairro = 'Zona Checkout ' + Date.now();

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    // cria bairro com taxa 12
    await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { bairro: nomeBairro, taxa: 12, tempo_extra_min: 0 }
    });
    // cria produto
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'Produto Bairro ' + Date.now(), preco: 30, estoque: 10 }
    });
    prodId = (await prod.json()).produto.id;
    // cria cliente
    const email = 'bairro-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Bairro', email, senha: 'senha123' } });const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); 
    clienteT = _rd.token;
  });

  test('pedido com bairro cadastrado usa taxa da zona', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1 }],
        tipo_entrega: 'entrega',
        forma_pagamento: 'pix',
        endereco: {
          rua: 'Rua X', numero: '100', bairro: nomeBairro,
          cidade: 'SP', cep: '01000-000'
        }
      }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.pedido.taxa_entrega).toBe(12);
  });

  test('pedido com bairro nao cadastrado usa taxa fixa', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1 }],
        tipo_entrega: 'entrega',
        forma_pagamento: 'pix',
        endereco: {
          rua: 'Rua Y', numero: '200', bairro: 'Bairro Que Nao Existe ' + Date.now(),
          cidade: 'SP', cep: '01000-000'
        }
      }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    // Deve ser a taxa fixa (default 5)
    expect(data.pedido.taxa_entrega).toBeGreaterThan(0);
    expect(data.pedido.taxa_entrega).not.toBe(12);
  });
});