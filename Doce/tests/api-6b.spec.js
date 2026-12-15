import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Cupons (admin)', () => {
  let token = null;
  const codigo = 'TESTE' + Date.now();

  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('admin cria cupom percentual', async ({ request }) => {
    const r = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo, tipo: 'percentual', valor: 10, minimo_compra: 0 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.cupom.codigo).toBe(codigo.toUpperCase());
    expect(data.cupom.tipo).toBe('percentual');
  });

  test('admin lista cupons', async ({ request }) => {
    const r = await request.get('/api/cupons', { headers: { Authorization: 'Bearer ' + token } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.cupons)).toBeTruthy();
    expect(data.cupons.some(c => c.codigo === codigo.toUpperCase())).toBeTruthy();
  });

  test('cupom duplicado retorna 409', async ({ request }) => {
    const codigoDup = 'DUP' + Date.now() + Math.floor(Math.random() * 1000);
    // Cria a primeira vez
    const r1 = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo: codigoDup, tipo: 'percentual', valor: 5 }
    });
    expect(r1.ok()).toBeTruthy();
    // Tenta criar de novo com o mesmo codigo
    const r2 = await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + token },
      data: { codigo: codigoDup, tipo: 'percentual', valor: 5 }
    });
    expect(r2.status()).toBe(409);
  });

  test('cupom sem token admin retorna 401/403', async ({ request }) => {
    const r = await request.get('/api/cupons');
    expect([401, 403]).toContain(r.status());
  });
});

test.describe('Cupons (cliente valida e aplica)', () => {
  let clienteToken = null;
  const codigo = 'CLI' + Date.now();

  test.beforeAll(async ({ request, baseURL }) => {
    const adminT = await adminToken(request);
    await request.post('/api/cupons', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { codigo, tipo: 'fixo', valor: 5, minimo_compra: 10 }
    });
    const email = 'cup-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Cupom', email, senha: 'senha123' } });
    if (reg.ok()) clienteToken = (await reg.json()).token;
  });

  test('validar cupom valido', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo, subtotal: 20 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.desconto).toBe(5);
  });

  test('validar cupom com subtotal abaixo do minimo retorna 400', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo, subtotal: 5 }
    });
    expect(r.status()).toBe(400);
  });

  test('validar cupom inexistente retorna 400', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const r = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo: 'NAOEXISTE9999', subtotal: 20 }
    });
    expect(r.status()).toBe(400);
  });
});