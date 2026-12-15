import { test as setup } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';

const ADMIN_STATE = '.auth/admin.json';

setup('autenticar como admin', async ({ page }) => {
  mkdirSync(dirname(ADMIN_STATE), { recursive: true });
  await page.goto('/admin/login.html');
  await page.fill('#email', 'admin@docegula.com');
  await page.fill('#senha', 'admin123');
  await page.click('button[type="submit"]');
  await page.waitForURL('**/admin/', { timeout: 10000 });
  await page.context().storageState({ path: ADMIN_STATE });
});