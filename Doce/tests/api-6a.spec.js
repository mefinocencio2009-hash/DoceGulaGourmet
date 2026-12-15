import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

test.describe('Refresh token', () => {
  test('login retorna access + refresh', async ({ request }) => {
    const res = await request.post('/api/auth/login', { data: ADMIN });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.token).toBeTruthy();
    expect(data.refresh_token).toBeTruthy();
  });

  test('refresh valido gera novo access token', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: login.refresh_token } });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.token).toBeTruthy();
    expect(data.token).not.toBe(login.token);
  });

  test('refresh invalido retorna 401', async ({ request }) => {
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: 'invalido' } });
    expect(res.status()).toBe(401);
  });

  test('logout revoga refresh token', async ({ request }) => {
    const login = await (await request.post('/api/auth/login', { data: ADMIN })).json();
    await request.post('/api/auth/logout', { data: { refresh_token: login.refresh_token } });
    const res = await request.post('/api/auth/refresh', { data: { refresh_token: login.refresh_token } });
    expect(res.status()).toBe(401);
  });
});

test.describe('Enderecos (precisa de cliente)', () => {
  let clienteToken = null;

  test.beforeAll(async ({ request }) => {
    const email = 'cli-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', {
      data: { nome: 'Cliente Endereco', email, senha: 'senha123' }
    });
    if (reg.ok()) {
      const data = await reg.json();
      clienteToken = data.token;
    }
  });

  test('sem token retorna 401', async ({ request }) => {
    const res = await request.get('/api/enderecos');
    expect(res.status()).toBe(401);
  });

  test('cliente cria endereco', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.post('/api/enderecos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { rua: 'Rua A', numero: '123', bairro: 'Centro', cidade: 'SP', cep: '01000-000' }
    });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(data.endereco.rua).toBe('Rua A');
    expect(data.endereco.padrao).toBe(1);
  });

  test('lista enderecos do cliente', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.get('/api/enderecos', { headers: { Authorization: 'Bearer ' + clienteToken } });
    expect(res.ok()).toBeTruthy();
    const data = await res.json();
    expect(Array.isArray(data.enderecos)).toBeTruthy();
  });

  test('validacao: falta rua', async ({ request }) => {
    test.skip(!clienteToken, 'sem cliente');
    const res = await request.post('/api/enderecos', {
      headers: { Authorization: 'Bearer ' + clienteToken },
      data: { numero: '1', bairro: 'B', cidade: 'C', cep: '01000-000' }
    });
    expect(res.status()).toBe(400);
  });
});