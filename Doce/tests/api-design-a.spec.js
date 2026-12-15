import { test, expect } from '@playwright/test';

test.describe('Design Phase A', () => {
  test('API retorna badges nos produtos', async ({ request }) => {
    const r = await request.get('/api/produtos');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.produtos.length).toBeGreaterThan(0);
    const p = data.produtos[0];
    expect(typeof p.badge_top).toBe('boolean');
    expect(typeof p.badge_novo).toBe('boolean');
  });

  test('home tem hero com imagem', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.hero-image img')).toBeVisible();
    await expect(page.locator('.hero-badge-floating')).toBeVisible();
    await expect(page.locator('.hero-social-proof')).toBeVisible();
  });

  test('home tem secao como funciona', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.como-funciona-section')).toBeVisible();
    await expect(page.locator('.passos-grid .passo')).toHaveCount(3);
  });

  test('home tem depoimentos', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.depoimentos-section')).toBeVisible();
    await expect(page.locator('.depoimento-card')).toHaveCount(3);
  });

  test('home tem CTA banner', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.cta-banner-section')).toBeVisible();
    await expect(page.locator('.cta-inner')).toBeVisible();
  });

  test('categorias sao visuais (nao pills)', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('#categorias .cat-visual', { timeout: 5000 });
    await expect(page.locator('#categorias .cat-visual')).not.toHaveCount(0);
  });
});