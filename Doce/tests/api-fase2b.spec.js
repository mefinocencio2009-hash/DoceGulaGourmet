import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Settings promo + sobre', () => {
  test('config publica inclui campos promo e sobre', async ({ request }) => {
    const r = await request.get('/api/config/publica');
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data).toHaveProperty('promo_ativo');
    expect(data).toHaveProperty('promo_titulo');
    expect(data).toHaveProperty('sobre_ativo');
    expect(data).toHaveProperty('sobre_titulo');
  });

  test('admin ativa promo e home mostra banner', async ({ request, page }) => {
    const token = await adminToken(request);
    // Salva com promo ativa
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { promo_ativo: '1', promo_titulo: 'Promo TESTE', promo_subtitulo: 'Subtitulo TESTE', promo_cor: 'primaria' }
    });
    // Home carrega
    await page.goto('/');
    await page.waitForSelector('#promo-banner:not(.hidden)', { timeout: 5000 });
    await expect(page.locator('#promo-titulo')).toContainText('Promo TESTE');
    // Restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { promo_ativo: '0' }
    });
  });

  test('admin ativa sobre e home mostra secao', async ({ request, page }) => {
    const token = await adminToken(request);
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { sobre_ativo: '1', sobre_titulo: 'Sobre TESTE', sobre_texto: 'Texto de teste' }
    });
    await page.goto('/');
    await page.waitForSelector('#sobre:not(.hidden)', { timeout: 5000 });
    await expect(page.locator('#sobre-titulo-h')).toContainText('Sobre TESTE');
    // Restaura
    await request.put('/api/config', {
      headers: { Authorization: 'Bearer ' + token },
      data: { sobre_ativo: '0' }
    });
  });
});