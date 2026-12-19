import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Escape de HTML (XSS)', () => {
  test('produto com HTML no nome e escapado no catalogo', async ({ page, request }) => {
    const t = await adminToken(request);
    const nomeMalicioso = '<img src=x onerror="window.__xss=1">ProdTeste' + Date.now();
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: nomeMalicioso, preco: 10, estoque: 5 }
    });
    expect(prod.ok()).toBeTruthy();
    const pid = (await prod.json()).produto.id;

    await page.goto('/');
    await page.waitForSelector('.produto-card', { timeout: 8000 });
    const html = await page.content();
    expect(html).toContain('&lt;img');
    const xssExec = await page.evaluate(() => window.__xss);
    expect(xssExec).toBeUndefined();

    await request.delete('/api/produtos/' + pid, { headers: { Authorization: 'Bearer ' + t } });
  });
});

test.describe('Gate de e-mail no checkout', () => {
  test('cliente nao verificado ve aviso ao abrir checkout', async ({ page, request }) => {
    const email = 'gate-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Gate Cliente', email, senha: 'senha123' } });
    const rd = await reg.json();

    await page.goto('/');
    await page.evaluate((data) => {
      localStorage.setItem('token', data.token);
      localStorage.setItem('refresh_token', data.refresh_token);
      localStorage.setItem('usuario', JSON.stringify(data.user));
      localStorage.setItem('carrinho', JSON.stringify([{ cart_key: '1|', produto_id: 1, nome: 'Teste', preco: 10, quantidade: 1, addons: [] }]));
    }, rd);

    await page.goto('/checkout.html');
    await expect(page.locator('#email-gate')).toBeVisible({ timeout: 5000 });
  });
});

test.describe('Admin trocar email (UI)', () => {
  test('formulario de email presente em /admin/conta.html', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', ADMIN.email);
    await page.fill('#senha', ADMIN.senha);
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });

    await page.goto('/admin/conta.html');
    await expect(page.locator('#form-email')).toBeVisible();
    await expect(page.locator('#email-novo')).toBeVisible();
    await expect(page.locator('#email-senha')).toBeVisible();
  });
});