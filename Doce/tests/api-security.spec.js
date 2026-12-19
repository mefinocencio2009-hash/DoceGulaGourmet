import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Verificacao de email obrigatoria', () => {
  test('cliente sem verificar nao pode criar pedido (403)', async ({ request }) => {
    const email = 'unverif-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Unverif', email, senha: 'senha123' } });
    const { token, user } = await reg.json();
    expect(user.email_verificado).toBe(false);

    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + token },
      data: { itens: [{ produto_id: 1, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(403);
    const data = await r.json();
    expect(data.code).toBe('EMAIL_NOT_VERIFIED');
  });

  test('apos verificar email, pedido funciona', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'VerifOk ' + Date.now(), preco: 10, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const email = 'verifok-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'VerifOk', email, senha: 'senha123' } });
    const regData = await reg.json();
    await request.post('/api/auth/verificar-email', { data: { token: regData.debug_token } });

    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + regData.token },
      data: { itens: [{ produto_id: pid, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.ok()).toBeTruthy();
  });
});

test.describe('Rotacao de refresh token', () => {
  test('refresh emite novo e revoga antigo', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    const oldRefresh = login.refresh_token;

    const r1 = await request.post('/api/auth/refresh', { data: { refresh_token: oldRefresh } });
    expect(r1.ok()).toBeTruthy();
    const d1 = await r1.json();
    expect(d1.refresh_token).toBeTruthy();
    expect(d1.refresh_token).not.toBe(oldRefresh);

    // Old should now be invalid
    const r2 = await request.post('/api/auth/refresh', { data: { refresh_token: oldRefresh } });
    expect(r2.status()).toBe(401);
  });
});

test.describe('Limites de pedido', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'LimProd ' + Date.now(), preco: 5, estoque: 100 }
    });
    prodId = (await prod.json()).produto.id;
    const email = 'lim-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Lim', email, senha: 'senha123' } });
    const rd = await reg.json();
    await request.post('/api/auth/verificar-email', { data: { token: rd.debug_token } });
    clienteT = rd.token;
  });

  test('mais de 50 itens retorna 400', async ({ request }) => {
    const itens = Array.from({ length: 51 }, () => ({ produto_id: prodId, quantidade: 1 }));
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: { itens, tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    expect(r.status()).toBe(400);
    expect((await r.json()).erro).toContain('50');
  });

  test('observacao de item >300 chars retorna 400', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1, observacao: 'x'.repeat(301) }],
        tipo_entrega: 'retirada', forma_pagamento: 'pix'
      }
    });
    expect(r.status()).toBe(400);
  });
});

test.describe('Trocar email (admin)', () => {
  test('exige senha atual', async ({ request }) => {
    const t = await adminToken(request);
    const r = await request.patch('/api/auth/email', {
      headers: { Authorization: 'Bearer ' + t },
      data: { senha_atual: 'errada', email_novo: 'novo@test.com' }
    });
    expect(r.status()).toBe(401);
  });

  test('nao aceita email duplicado', async ({ request }) => {
    const t = await adminToken(request);
    const r = await request.patch('/api/auth/email', {
      headers: { Authorization: 'Bearer ' + t },
      data: { senha_atual: 'admin123', email_novo: 'admin@docegula.com' }
    });
    expect(r.status()).toBe(400);
  });

  test('sem token retorna 401', async ({ request }) => {
    const r = await request.patch('/api/auth/email', {
      data: { senha_atual: 'admin123', email_novo: 'x@y.com' }
    });
    expect(r.status()).toBe(401);
  });
});