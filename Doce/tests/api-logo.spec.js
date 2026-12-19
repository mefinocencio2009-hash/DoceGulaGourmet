import { test, expect } from '@playwright/test';

test.describe('Logo oficial Doce Gula Gourmet', () => {
  test('icone PWA com chapeu', async ({ request }) => {
    const r = await request.get('/icons/icon.svg');
    expect(r.ok()).toBeTruthy();
    const svg = await r.text();
    expect(svg).toContain('<svg');
    expect(svg).toContain('stroke="#FFF7EF"');
  });

  test('manifest com nome Gourmet', async ({ request }) => {
    const r = await request.get('/manifest.json');
    expect(r.ok()).toBeTruthy();
    const m = await r.json();
    expect(m.name).toContain('Doce Gula Gourmet');
  });

  test('home: header com chapeu + nome + gourmet', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.site-header .logo .logo-hat')).toBeVisible();
    await expect(page.locator('.site-header .logo .logo-nome')).toHaveText('Doce Gula');
    await expect(page.locator('.site-header .logo .logo-sub')).toHaveText('Gourmet');
  });

  test('footer com logo Gourmet', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.site-footer .logo-nome', { timeout: 5000 });
    await expect(page.locator('.site-footer .logo-nome').first()).toHaveText('Doce Gula');
    await expect(page.locator('.site-footer .logo-sub').first()).toHaveText('Gourmet');
  });

  test('pagina de login admin tem o lockup', async ({ request }) => {
    const r = await request.get('/admin/login.html');
    const html = await r.text();
    expect(html).toContain('logo-lockup');
    expect(html).toContain('logo-hat');
  });
});

test.describe('Logo no admin (com storageState)', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar do admin com logo Gourmet', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-logo .logo-hat')).toBeVisible();
    await expect(page.locator('.sidebar-logo .logo-nome')).toHaveText('Doce Gula');
    await expect(page.locator('.sidebar-logo .logo-sub')).toHaveText('Gourmet');
  });
});