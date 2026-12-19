import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Configuracoes da loja', () => {
  let token = null;
  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('GET /api/config/publica retorna defaults', async ({ request }) => {
    const r = await request.get('/api/config/publica');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.tempo_entrega_min).toBeTruthy();
    expect(data.tempo_retirada_min).toBeTruthy();
    expect(data.pedido_minimo).toBeDefined();
    expect(data.taxa_entrega_fixa).toBeDefined();
  });

  test('GET /api/config sem auth retorna 401', async ({ request }) => {
    const r = await request.get('/api/config');
    expect(r.status()).toBe(401);
  });

  test('GET /api/config com admin retorna todas', async ({ request }) => {
    const r = await request.get('/api/config', { headers: { Authorization: 'Bearer ' + token } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.tempo_entrega_min).toBeTruthy();
  });

  test('PUT /api/config atualiza valores', async ({ request }) => {
    const antes = await (await request.get('/api/config', { headers: { Authorization: 'Bearer ' + token } })).json();
    const r = await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { tempo_entrega_min: '55' }
    });
    expect(r.ok()).toBeTruthy();
    const dep = await (await request.get('/api/config/publica')).json();
    expect(dep.tempo_entrega_min).toBe('55');
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { tempo_entrega_min: antes.tempo_entrega_min }
    });
  });
});

test.describe('Pedido minimo', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    // cria produto barato
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'Produto Min ' + Date.now(), preco: 5, estoque: 10 }
    });
    prodId = (await prod.json()).produto.id;
    // cria cliente
    const email = 'min-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Min', email, senha: 'senha123' } });const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); 
    clienteT = _rd.token;
  });

  test('pedido abaixo do minimo e bloqueado', async ({ request }) => {
    // ativa pedido_minimo = 20
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '20' }
    });
    // tenta criar pedido de R$5 (1 unidade do produto)
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens: [{ produto_id: prodId, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(400);
    const data = await r.json();
    expect(data.erro).toContain('minimo');
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '0' }
    });
  });

  test('pedido acima do minimo passa', async ({ request }) => {
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '20' }
    });
    // 5 unidades x R$5 = R$25
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens: [{ produto_id: prodId, quantidade: 5 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.ok()).toBeTruthy();
    // restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { pedido_minimo: '0' }
    });
  });
});