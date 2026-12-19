import { test, expect } from '@playwright/test';

test.describe('UX improvements', () => {
  test('header tem botao admin visivel', async ({ page }) => {
    await page.goto('/');
    const btn = page.locator('.btn-admin-top');
    await expect(btn).toBeVisible();
    const href = await btn.getAttribute('href');
    expect(href).toContain('/admin');
  });

  test('kanban card tem botao quick advance', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', 'admin@docegula.com');
    await page.fill('#senha', 'admin123');
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });

    // Cria um pedido via API para ter card no kanban
    const token = await page.evaluate(() => localStorage.getItem('token'));
    const prod = await page.request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + token },
      data: { nome: 'TesteQuick ' + Date.now(), preco: 10, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const email = 'quick-' + Date.now() + '@test.com';
    const reg = await page.request.post('/api/auth/register', { data: { nome: 'Quick', email, senha: 'senha123' } });
    const rd = await reg.json();
    await page.request.post('/api/auth/verificar-email', { data: { token: rd.debug_token } });

    await page.request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + rd.token },
      data: { itens: [{ produto_id: pid, quantidade: 1 }], tipo_entrega: 'retirada', forma_pagamento: 'pix' }
    });

    await page.goto('/admin/pedidos.html');
    await page.waitForSelector('.kanban-quick-btn', { timeout: 5000 });
    expect(await page.locator('.kanban-quick-btn').count()).toBeGreaterThan(0);
  });
});