import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Modo cozinha', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('pagina carrega', async ({ page }) => {
    await page.goto('/admin/cozinha.html');
    await expect(page.locator('.cz-header h1')).toBeVisible();
    await expect(page.locator('#cz-lista')).toBeVisible();
  });

  test('mostra cards de pedidos ativos', async ({ page, request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;

    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Cozinha ' + Date.now(), preco: 10, estoque: 5 }
    });
    const prodId = (await prod.json()).produto.id;

    const email = 'coz-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Cozinha', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const clienteToken = _rd.token;

    await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });

    await page.goto('/admin/cozinha.html');
    await page.waitForSelector('.cz-card', { timeout: 8000 });
    expect(await page.locator('.cz-card').count()).toBeGreaterThan(0);
  });
});

test.describe('Fidelidade', () => {
  test('endpoint exige auth', async ({ request }) => {
    const res = await request.get('/api/fidelidade');
    expect([401, 403]).toContain(res.status());
  });

  test('cliente novo tem 0 gasto e proximo marco 100', async ({ request }) => {
    const email = 'fid-novo-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Novo', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const token = _rd.token;
    const res = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + token } });
    const data = await res.json();
    expect(data.total_gasto).toBe(0);
    expect(data.cupons.length).toBe(0);
    expect(data.proximo_marco).toBe(100);
    expect(data.quanto_falta).toBe(100);
  });

  test('cliente ganha cupom ao atingir R$100', async ({ request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;

    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Produto Fid ' + Date.now(), preco: 50, estoque: 10 }
    });
    const prodId = (await prod.json()).produto.id;

    const email = 'fid-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Fid', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const clienteToken = _rd.token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 3 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    const pedidoId = (await pedido.json()).pedido.id;

    const patch = await request.patch('/api/pedidos/' + pedidoId + '/status', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { status: 'ENTREGUE' }
    });
    expect(patch.ok()).toBeTruthy();
    const patchData = await patch.json();
    expect(patchData.cupons_fidelidade.length).toBeGreaterThan(0);

    const fid = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + clienteToken } });
    const fidData = await fid.json();
    expect(fidData.total_gasto).toBeGreaterThanOrEqual(100);
    expect(fidData.cupons.length).toBeGreaterThan(0);
    expect(fidData.cupons[0].cupom_codigo).toMatch(/^FID-/);
  });

  test('cupom de fidelidade pode ser aplicado no checkout', async ({ request }) => {
    const adminLogin = await request.post('/api/auth/login', { data: ADMIN });
    const adminToken = (await adminLogin.json()).token;
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { nome: 'Produto Fid Checkout ' + Date.now(), preco: 50, estoque: 10 }
    });
    const prodId = (await prod.json()).produto.id;
    const email = 'fidck-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Fid Checkout', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const clienteToken = _rd.token;

    const pedido1 = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { itens: [{ produto_id: prodId, quantidade: 3 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });
    const pedidoId = (await pedido1.json()).pedido.id;
    await request.patch('/api/pedidos/' + pedidoId + '/status', {
      headers: { Authorization: 'Bearer ' + adminToken },
      data: { status: 'ENTREGUE' }
    });

    const fid = await request.get('/api/fidelidade', { headers: { Authorization: 'Bearer ' + clienteToken } });
    const fidData = await fid.json();
    const codigoFid = fidData.cupons[0].cupom_codigo;

    const valid = await request.post('/api/cupons/validar', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { codigo: codigoFid, subtotal: 100 }
    });
    expect(valid.ok()).toBeTruthy();
    const validData = await valid.json();
    expect(validData.desconto).toBe(15);
  });
});