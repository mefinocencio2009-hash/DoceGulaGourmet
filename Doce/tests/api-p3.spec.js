import { test, expect } from '@playwright/test';

test.describe('Verificacao de email', () => {
  test('register retorna debug_token em dev', async ({ request }) => {
    const email = 'verif-' + Date.now() + '@test.com';
    const r = await request.post('/api/auth/register', { data: { nome: 'Verif User', email, senha: 'senha123' } });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.user.email_verificado).toBeFalsy();
    expect(data.debug_token).toBeTruthy();
  });

  test('verificar com token valido funciona', async ({ request }) => {
    const email = 'verif2-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Verif2', email, senha: 'senha123' } });
    const token = (await reg.json()).debug_token;

    const v = await request.post('/api/auth/verificar-email', { data: { token } });
    expect(v.ok()).toBeTruthy();

    const login = await request.post('/api/auth/login', { data: { email, senha: 'senha123' } });
    expect(login.ok()).toBeTruthy();
    const ld = await login.json();
    expect(ld.user.email_verificado).toBe(true);
  });

  test('verificar com token invalido retorna 400', async ({ request }) => {
    const r = await request.post('/api/auth/verificar-email', { data: { token: 'invalido123' } });
    expect(r.status()).toBe(400);
  });
});

test.describe('Recuperacao de senha', () => {
  test('esqueci-senha retorna OK mesmo com email inexistente', async ({ request }) => {
    const r = await request.post('/api/auth/esqueci-senha', { data: { email: 'naoexiste-' + Date.now() + '@test.com' } });
    expect(r.ok()).toBeTruthy();
    expect((await r.json()).ok).toBe(true);
  });

  test('fluxo completo: esqueci + reset + login com nova senha', async ({ request }) => {
    const email = 'reset-' + Date.now() + '@test.com';
    await request.post('/api/auth/register', { data: { nome: 'Reset User', email, senha: 'senhaAntiga123' } });

    const esq = await request.post('/api/auth/esqueci-senha', { data: { email } });
    expect(esq.ok()).toBeTruthy();
    const debugToken = (await esq.json()).debug_reset_token;
    expect(debugToken).toBeTruthy();

    const reset = await request.post('/api/auth/resetar-senha', { data: { token: debugToken, senha_nova: 'senhaNova456' } });
    expect(reset.ok()).toBeTruthy();

    const loginAntigo = await request.post('/api/auth/login', { data: { email, senha: 'senhaAntiga123' } });
    expect(loginAntigo.status()).toBe(401);

    const loginNovo = await request.post('/api/auth/login', { data: { email, senha: 'senhaNova456' } });
    expect(loginNovo.ok()).toBeTruthy();
  });

  test('reset com token invalido retorna 400', async ({ request }) => {
    const r = await request.post('/api/auth/resetar-senha', { data: { token: 'invalido', senha_nova: 'novaSenha123' } });
    expect(r.status()).toBe(400);
  });

  test('reset com senha curta retorna 400', async ({ request }) => {
    const email = 'curta-' + Date.now() + '@test.com';
    await request.post('/api/auth/register', { data: { nome: 'Curta', email, senha: 'senha123' } });
    const esq = await request.post('/api/auth/esqueci-senha', { data: { email } });
    const token = (await esq.json()).debug_reset_token;
    const r = await request.post('/api/auth/resetar-senha', { data: { token, senha_nova: 'curta' } });
    expect(r.status()).toBe(400);
  });
});