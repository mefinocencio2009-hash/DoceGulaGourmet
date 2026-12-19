import { test, expect } from '@playwright/test';

test.describe('Admin polish', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar tem SVG icons (nao mais letras)', async ({ page }) => {
    await page.goto('/admin/');
    const svgs = await page.locator('.sidebar-nav .nav-icone svg').count();
    expect(svgs).toBeGreaterThan(5);
  });

  test('KPIs tem icone SVG', async ({ page }) => {
    await page.goto('/admin/');
    const icons = await page.locator('.kpi-card .kpi-icon svg').count();
    expect(icons).toBe(4);
  });

  test('KPI tem classe de cor (blue/green/yellow/purple)', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.kpi-card.kpi-blue')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-green')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-yellow')).toHaveCount(1);
    await expect(page.locator('.kpi-card.kpi-purple')).toHaveCount(1);
  });

  test('sidebar ainda navega (labels presentes)', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-nav a:has-text("Pedidos")')).toBeVisible();
    await expect(page.locator('.sidebar-nav a:has-text("Produtos")')).toBeVisible();
  });
});