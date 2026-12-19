import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Adicionais (admin CRUD)', () => {
  test('admin cria addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonTest ' + Date.now(), preco: 20, estoque: 10 }
    });
    const pid = (await prod.json()).produto.id;

    const addon = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon extra', preco: 3.50 }
    });
    expect(addon.ok()).toBeTruthy();
    const ad = await addon.json();
    expect(ad.addon.nome).toBe('Bacon extra');
    expect(ad.addon.preco).toBe(3.50);
  });

  test('admin lista addons (publico e admin)', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonList ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Queijo', preco: 2 }
    });

    const pub = await request.get('/api/produtos/' + pid + '/addons');
    expect(pub.ok()).toBeTruthy();
    const pubData = await pub.json();
    expect(pubData.addons.length).toBe(1);

    const adm = await request.get('/api/produtos/' + pid + '/addons/admin', {
      headers: { Authorization: 'Bearer ' + t }
    });
    expect(adm.ok()).toBeTruthy();
  });

  test('admin atualiza addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonUpd ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Ovo', preco: 2 }
    });
    const aid = (await adRes.json()).addon.id;

    const upd = await request.put('/api/addons/' + aid, {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Ovo frito', preco: 3 }
    });
    expect(upd.ok()).toBeTruthy();
    const updData = await upd.json();
    expect(updData.addon.nome).toBe('Ovo frito');
    expect(updData.addon.preco).toBe(3);
  });

  test('admin deleta addon', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonDel ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;
    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Temporario', preco: 1 }
    });
    const aid = (await adRes.json()).addon.id;

    const del = await request.delete('/api/addons/' + aid, {
      headers: { Authorization: 'Bearer ' + t }
    });
    expect(del.status()).toBe(204);
  });
});

test.describe('Adicionais (pedido)', () => {
  test('pedido com addon soma preco e cria snapshot', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonOrder ' + Date.now(), preco: 20, estoque: 10 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon', preco: 3 }
    });
    const aid = (await adRes.json()).addon.id;

    const email = 'addon-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Addon', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const cliToken = _rd.token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pid, quantidade: 2, addons: [aid] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.ok()).toBeTruthy();
    const pd = await pedido.json();
    // 2x (20 + 3) = 46
    expect(pd.pedido.total).toBe(46);
    expect(pd.pedido.itens[0].addons.length).toBe(1);
    expect(pd.pedido.itens[0].addons[0].addon_nome).toBe('Bacon');
    expect(pd.pedido.itens[0].addons[0].preco_unitario).toBe(3);
  });

  test('pedido com addon de outro produto retorna 400', async ({ request }) => {
    const t = await adminToken(request);
    const prodA = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'ProdA ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pidA = (await prodA.json()).produto.id;
    const prodB = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'ProdB ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pidB = (await prodB.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pidA + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Bacon A', preco: 3 }
    });
    const aidA = (await adRes.json()).addon.id;

    const email = 'err-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Err', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const cliToken = _rd.token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pidB, quantidade: 1, addons: [aidA] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.status()).toBe(400);
  });

  test('addon inativo nao pode ser usado', async ({ request }) => {
    const t = await adminToken(request);
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'AddonInativo ' + Date.now(), preco: 15, estoque: 5 }
    });
    const pid = (await prod.json()).produto.id;

    const adRes = await request.post('/api/produtos/' + pid + '/addons', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: 'Inativo', preco: 3 }
    });
    const aid = (await adRes.json()).addon.id;
    await request.patch('/api/addons/' + aid + '/ativo', {
      headers: { Authorization: 'Bearer ' + t }
    });

    const email = 'inativo-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Inativo', email, senha: 'senha123' } });
    const _rd = await reg.json(); if (_rd.debug_token) await request.post('/api/auth/verificar-email', { data: { token: _rd.debug_token } }); const cliToken = _rd.token;

    const pedido = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + cliToken },
      data: {
        itens: [{ produto_id: pid, quantidade: 1, addons: [aid] }],
        tipo_entrega: 'retirada',
        forma_pagamento: 'pix'
      }
    });
    expect(pedido.status()).toBe(400);
  });
});