import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('API', () => {
  test('health check responde ok', async ({ request }) => {
    const res = await request.get('/api/health');
    expect(res.ok()).toBeTruthy();
    expect((await res.json()).status).toBe('ok');
  });
  test('produtos publicos carregam', async ({ request }) => {
    const res = await request.get('/api/produtos');
    expect(res.ok()).toBeTruthy();
    expect(Array.isArray((await res.json()).produtos)).toBeTruthy();
  });
  test('categorias publicas carregam', async ({ request }) => {
    const res = await request.get('/api/categorias');
    expect(res.ok()).toBeTruthy();
    expect(Array.isArray((await res.json()).categorias)).toBeTruthy();
  });
  test('rota admin sem token retorna 401', async ({ request }) => {
    const res = await request.get('/api/admin/stats/kpis');
    expect(res.status()).toBe(401);
  });
});

test.describe('Site do cliente', () => {
  test('home carrega com logo e hero', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.site-header .logo')).toContainText('Doce Gula');
    await expect(page.locator('.hero-section h1')).toBeVisible();
  });
  test('catalogo carrega produtos', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card, .carrinho-vazio', { timeout: 8000 });
    const cards = await page.locator('.produto-card').count();
    const vazio = await page.locator('.carrinho-vazio').count();
    expect(cards + vazio).toBeGreaterThan(0);
  });
  test('botao Carrinho abre o drawer', async ({ page }) => {
    await page.goto('/');
    await page.click('#btn-carrinho');
    await expect(page.locator('#carrinho-drawer')).toBeVisible();
  });
  test('botao Entrar abre modal de login', async ({ page }) => {
    await page.goto('/');
    await page.click('#btn-login');
    await expect(page.locator('#login-modal')).toBeVisible();
  });
});

test.describe('Login admin (sem storageState, testa o fluxo)', () => {
  test('login de admin funciona e retorna refresh_token', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', ADMIN.email);
    await page.fill('#senha', ADMIN.senha);
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });
    const tokens = await page.evaluate(() => ({
      token: localStorage.getItem('token'),
      refresh: localStorage.getItem('refresh_token')
    }));
    expect(tokens.token).toBeTruthy();
    expect(tokens.refresh).toBeTruthy();
  });
});

test.describe('Admin (com storageState)', () => {
  test.use({ storageState: '.auth/admin.json' });

  test('sidebar mostra nome e botao Sair', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('.sidebar-user')).toContainText('Admin Doce Gula');
    await expect(page.locator('.btn-sair')).toBeVisible();
  });

  test('sidebar navega para todas as paginas', async ({ page }) => {
    await page.goto('/admin/');
    await page.click('.sidebar-nav a:has-text("Pedidos")');
    await page.waitForURL('**/admin/pedidos.html');
    await page.click('.sidebar-nav a:has-text("Produtos")');
    await page.waitForURL('**/admin/produtos.html');
    await page.click('.sidebar-nav a:has-text("Categorias")');
    await page.waitForURL('**/admin/categorias.html');
    await page.click('.sidebar-nav a:has-text("Dashboard")');
    await page.waitForURL('**/admin/');
  });

  test('dashboard: KPIs carregam dados', async ({ page }) => {
    await page.goto('/admin/');
    await expect(page.locator('#kpi-pedidos')).not.toHaveText('-', { timeout: 5000 });
    await expect(page.locator('#kpi-faturamento')).not.toHaveText('-', { timeout: 5000 });
  });

  test('dashboard: 3 graficos renderizam', async ({ page }) => {
    await page.goto('/admin/');
    await page.waitForSelector('#chart-vendas', { timeout: 5000 });
    await expect(page.locator('#chart-vendas')).toBeVisible();
    await expect(page.locator('#chart-top')).toBeVisible();
    await expect(page.locator('#chart-categorias')).toBeVisible();
  });

  test('pedidos: kanban tem 6 colunas', async ({ page }) => {
    await page.goto('/admin/pedidos.html');
    await expect(page.locator('.kanban-col')).toHaveCount(6);
  });

  test('pedidos: modal abre e fecha com X', async ({ page }) => {
    await page.goto('/admin/pedidos.html');
    const cards = await page.locator('.kanban-card').count();
    if (cards === 0) { test.skip(); return; }
    await page.locator('.kanban-card').first().click();
    await expect(page.locator('#modal-pedido')).toBeVisible();
    await page.locator('#modal-pedido .btn-fechar').click();
    await expect(page.locator('#modal-pedido')).toBeHidden();
  });

  test('produtos: botao Novo produto abre modal', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('produtos: X fecha o modal', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('produtos: tabela carrega', async ({ page }) => {
    await page.goto('/admin/produtos.html');
    await page.waitForSelector('#tbody-produtos tr', { timeout: 5000 });
    expect(await page.locator('#tbody-produtos tr').count()).toBeGreaterThan(0);
  });

  test('categorias: botao Nova categoria abre modal', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('categorias: X fecha o modal', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('categorias: tabela carrega', async ({ page }) => {
    await page.goto('/admin/categorias.html');
    await page.waitForSelector('#tbody-cats tr', { timeout: 5000 });
    expect(await page.locator('#tbody-cats tr').count()).toBeGreaterThan(0);
  });

  test('botao Sair faz logout', async ({ page }) => {
    await page.goto('/admin/');
    await page.click('.btn-sair');
    await page.waitForURL('**/admin/login.html');
    const token = await page.evaluate(() => localStorage.getItem('token'));
    expect(token).toBeNull();
  });
});