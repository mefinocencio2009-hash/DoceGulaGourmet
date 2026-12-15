import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Paginacao de produtos', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('endpoint retorna metadata de paginacao', async ({ request }) => {
    const r = await request.get('/api/produtos/admin/todos?pagina=1&por_pagina=5', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(typeof data.total).toBe('number');
    expect(data.pagina).toBe(1);
    expect(data.por_pagina).toBe(5);
    expect(typeof data.total_paginas).toBe('number');
    expect(Array.isArray(data.produtos)).toBeTruthy();
  });

  test('pagina 2 retorna produtos diferentes (se existir)', async ({ request }) => {
    const r1 = await request.get('/api/produtos/admin/todos?pagina=1&por_pagina=1', {
      headers: { Authorization: 'Bearer ' + token }
    });
    const d1 = await r1.json();
    if (d1.total_paginas < 2) { test.skip(); return; }

    const r2 = await request.get('/api/produtos/admin/todos?pagina=2&por_pagina=1', {
      headers: { Authorization: 'Bearer ' + token }
    });
    const d2 = await r2.json();
    expect(d1.produtos[0].id).not.toBe(d2.produtos[0].id);
  });
});

test.describe('Filtro de periodo no dashboard', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('kpis aceita periodo=hoje', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=hoje', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.periodo).toBe('hoje');
    expect(typeof data.pedidos_hoje).toBe('number');
    expect(typeof data.faturamento_hoje).toBe('number');
  });

  test('kpis aceita periodo=7d', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=7d', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).periodo).toBe('7d');
  });

  test('kpis aceita periodo=30d', async ({ request }) => {
    const r = await request.get('/api/admin/stats/kpis?periodo=30d', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).periodo).toBe('30d');
  });

  test('vendas-por-dia aceita dias=30', async ({ request }) => {
    const r = await request.get('/api/admin/stats/vendas-por-dia?dias=30', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.dias)).toBeTruthy();
  });
});

test.describe('Paginacao de pedidos (API)', () => {
  let token = null;
  test.beforeAll(async ({ request }) => {
    const r = await request.post('/api/auth/login', { data: ADMIN });
    token = (await r.json()).token;
  });

  test('retorna metadata de paginacao', async ({ request }) => {
    const r = await request.get('/api/pedidos?pagina=1&por_pagina=10', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(typeof data.total).toBe('number');
    expect(data.pagina).toBe(1);
    expect(data.por_pagina).toBe(10);
    expect(typeof data.total_paginas).toBe('number');
  });

  test('por_pagina=500 funciona para Kanban', async ({ request }) => {
    const r = await request.get('/api/pedidos?por_pagina=500', {
      headers: { Authorization: 'Bearer ' + token }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.pedidos)).toBeTruthy();
  });
});