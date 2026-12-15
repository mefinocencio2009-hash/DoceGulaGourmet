import { test, expect } from '@playwright/test';

test.describe('Mais pedidos (home)', () => {
  test('endpoint publico retorna lista', async ({ request }) => {
    const r = await request.get('/api/produtos/mais-pedidos?limit=6');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(Array.isArray(data.produtos)).toBeTruthy();
  });

  test('limit funciona', async ({ request }) => {
    const r = await request.get('/api/produtos/mais-pedidos?limit=2');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.produtos.length).toBeLessThanOrEqual(2);
  });
});

test.describe('Modal de produto (UI)', () => {
  test('clicar no card abre modal', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card', { timeout: 8000 });
    const card = page.locator('.produto-card').first();
    await card.locator('.produto-img').click();
    await expect(page.locator('#produto-modal')).toBeVisible();
    await expect(page.locator('#pm-nome')).not.toBeEmpty();
  });
});