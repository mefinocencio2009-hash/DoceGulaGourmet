# setup-testes.ps1 - Configura Playwright + suite de testes
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

New-File "playwright.config.js" @'
import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  timeout: 30000,
  fullyParallel: false,
  workers: 1,
  reporter: 'list',
  use: {
    baseURL: 'http://localhost:3000',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure'
  },
  projects: [{ name: 'chromium', use: { browserName: 'chromium' } }],
  webServer: {
    command: 'npm run dev',
    url: 'http://localhost:3000/api/health',
    reuseExistingServer: true,
    timeout: 30000,
    stdout: 'ignore',
    stderr: 'pipe'
  }
});
'@

New-File "tests/smoke.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function loginAdmin(page) {
  await page.goto('/admin/login.html');
  await page.fill('#email', ADMIN.email);
  await page.fill('#senha', ADMIN.senha);
  await page.click('button[type="submit"]');
  await page.waitForURL('**/admin/', { timeout: 5000 });
}

test.describe('API', () => {
  test('health check responde ok', async ({ request }) => {
    const res = await request.get('/api/health');
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.status).toBe('ok');
  });

  test('produtos publicos carregam', async ({ request }) => {
    const res = await request.get('/api/produtos');
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(Array.isArray(data.produtos)).toBeTruthy();
  });

  test('categorias publicas carregam', async ({ request }) => {
    const res = await request.get('/api/categorias');
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(Array.isArray(data.categorias)).toBeTruthy();
  });

  test('rota admin sem token retorna 401', async ({ request }) => {
    const res = await request.get('/api/admin/stats/kpis');
    expect(res.status()).toBe(401);
  });
});

test.describe('Site do cliente', () => {
  test('home carrega com logo e hero', async ({ page }) => {
    await page.goto('/');
    await expect(page.locator('.logo')).toContainText('Doce Gula');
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

test.describe('Admin', () => {
  test('login de admin funciona', async ({ page }) => {
    await loginAdmin(page);
    expect(page.url()).toContain('/admin/');
  });

  test('sidebar mostra nome e botao Sair', async ({ page }) => {
    await loginAdmin(page);
    await expect(page.locator('.sidebar-user')).toContainText('Admin Doce Gula');
    await expect(page.locator('.btn-sair')).toBeVisible();
  });

  test('sidebar navega para todas as paginas', async ({ page }) => {
    await loginAdmin(page);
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
    await loginAdmin(page);
    await expect(page.locator('#kpi-pedidos')).not.toHaveText('-', { timeout: 5000 });
    await expect(page.locator('#kpi-faturamento')).not.toHaveText('-', { timeout: 5000 });
  });

  test('dashboard: 3 graficos renderizam', async ({ page }) => {
    await loginAdmin(page);
    await page.waitForSelector('#chart-vendas', { timeout: 5000 });
    await expect(page.locator('#chart-vendas')).toBeVisible();
    await expect(page.locator('#chart-top')).toBeVisible();
    await expect(page.locator('#chart-categorias')).toBeVisible();
  });

  test('pedidos: kanban tem 6 colunas', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/pedidos.html');
    await expect(page.locator('.kanban-col')).toHaveCount(6);
  });

  test('pedidos: modal abre e fecha com X', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/pedidos.html');
    const cards = await page.locator('.kanban-card').count();
    if (cards === 0) { test.skip(); return; }
    await page.locator('.kanban-card').first().click();
    await expect(page.locator('#modal-pedido')).toBeVisible();
    await page.locator('#modal-pedido .btn-fechar').click();
    await expect(page.locator('#modal-pedido')).toBeHidden();
  });

  test('produtos: botao Novo produto abre modal', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('produtos: X fecha o modal', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/produtos.html');
    await page.click('button:has-text("+ Novo produto")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('produtos: tabela carrega', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/produtos.html');
    await page.waitForSelector('#tbody-produtos tr', { timeout: 5000 });
    const linhas = await page.locator('#tbody-produtos tr').count();
    expect(linhas).toBeGreaterThan(0);
  });

  test('categorias: botao Nova categoria abre modal', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
  });

  test('categorias: X fecha o modal', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/categorias.html');
    await page.click('button:has-text("+ Nova categoria")');
    await expect(page.locator('#modal-form')).toBeVisible();
    await page.locator('#modal-form .btn-fechar').click();
    await expect(page.locator('#modal-form')).toBeHidden();
  });

  test('categorias: tabela carrega', async ({ page }) => {
    await loginAdmin(page);
    await page.goto('/admin/categorias.html');
    await page.waitForSelector('#tbody-cats tr', { timeout: 5000 });
    const linhas = await page.locator('#tbody-cats tr').count();
    expect(linhas).toBeGreaterThan(0);
  });

  test('botao Sair faz logout', async ({ page }) => {
    await loginAdmin(page);
    await page.click('.btn-sair');
    await page.waitForURL('**/admin/login.html');
    const token = await page.evaluate(() => localStorage.getItem('token'));
    expect(token).toBeNull();
  });
});
'@

# Atualiza package.json com script de teste
$pkgPath = Join-Path (Get-Location) "package.json"
$pkg = Get-Content $pkgPath -Raw | ConvertFrom-Json
$pkg.scripts | Add-Member -NotePropertyName "test" -NotePropertyValue "playwright test" -Force
$pkg.scripts | Add-Member -NotePropertyName "test:ui" -NotePropertyValue "playwright test --ui" -Force
$pkg.scripts | Add-Member -NotePropertyName "test:headed" -NotePropertyValue "playwright test --headed" -Force
$pkg | ConvertTo-Json -Depth 10 | Set-Content $pkgPath -Encoding UTF8
Write-Host "OK  package.json (scripts: test, test:ui, test:headed)" -ForegroundColor Green

Write-Host ""
Write-Host "Setup completo. Rode: npm test" -ForegroundColor Cyan