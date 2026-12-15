import { test, expect } from '@playwright/test';

test.describe('Design Phase 2', () => {
  test('carrinho mostra thumbnail do produto', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card [data-add]', { timeout: 8000 });
    await page.locator('.produto-card [data-add]').first().click();
    await page.click('#btn-carrinho');
    await page.waitForSelector('.item-thumb', { timeout: 5000 });
    await expect(page.locator('.item-thumb').first()).toBeVisible();
  });

  test('carrinho tem secao de sugestoes', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card [data-add]', { timeout: 8000 });
    await page.locator('.produto-card [data-add]').first().click();
    await page.click('#btn-carrinho');
    await page.waitForSelector('#carrinho-sugestoes', { timeout: 3000 });
    const secao = page.locator('#carrinho-sugestoes');
    expect(await secao.count()).toBeGreaterThan(0);
  });

  test('checkout.html contem step indicator', async ({ request }) => {
    const r = await request.get('/checkout.html');
    const html = await r.text();
    expect(html).toContain('checkout-steps');
    expect(html).toContain('checkout-step');
  });

  test('pedido.html contem ETA e WhatsApp', async ({ request }) => {
    const r = await request.get('/pedido.html');
    const html = await r.text();
    expect(html).toContain('pedido-eta');
    expect(html).toContain('pedido-whatsapp');
  });

  test('carrinho.js exporta carregarSugestoesCarrinho e item-thumb', async ({ request }) => {
    const r = await request.get('/js/carrinho.js');
    const js = await r.text();
    expect(js).toContain('carregarSugestoesCarrinho');
    expect(js).toContain('item-thumb');
  });

  test('pedido.js exporta renderEta e renderWhatsApp', async ({ request }) => {
    const r = await request.get('/js/pedido.js');
    const js = await r.text();
    expect(js).toContain('renderEta');
    expect(js).toContain('renderWhatsApp');
  });
});