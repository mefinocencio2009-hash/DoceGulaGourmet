import db from '../config/db.js';
import { validarCupomDb } from './couponController.js';
import { verificarFidelidade } from './loyaltyController.js';

const STATUS_VALIDOS = ['PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA','ENTREGUE','CANCELADO'];
const FORMAS_PGTO = ['pix','dinheiro','cartao_entrega'];
const TIPOS_ENTREGA = ['entrega','retirada'];

function getSettings() {
  const rows = db.prepare('SELECT key, value FROM settings').all();
  const out = {};
  for (const r of rows) out[r.key] = r.value;
  return out;
}

const criarPedidoTx = db.transaction((cliente_id, payload) => {
  const cfg = getSettings();
  const { itens, tipo_entrega, forma_pagamento, endereco, observacao, cupom_codigo } = payload;
  if (!Array.isArray(itens) || itens.length === 0) throw { status: 400, message: 'Pedido deve ter pelo menos 1 item' };
  if (itens.length > 50) throw { status: 400, message: 'Maximo de 50 itens por pedido' };
  if (!FORMAS_PGTO.includes(forma_pagamento)) throw { status: 400, message: 'Forma de pagamento invalida' };
  if (!TIPOS_ENTREGA.includes(tipo_entrega)) throw { status: 400, message: 'Tipo de entrega invalido' };
  if (tipo_entrega === 'entrega') {
    if (!endereco || !endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
      throw { status: 400, message: 'Endereco completo e obrigatorio para entrega' };
    }
  }

  let subtotal = 0;
  const processados = [];
  for (const item of itens) {
    const qtd = Number(item.quantidade);
    if (!Number.isInteger(qtd) || qtd <= 0) throw { status: 400, message: 'Quantidade invalida' };
    const produto = db.prepare('SELECT * FROM products WHERE id = ? AND ativo = 1').get(item.produto_id);
    if (!produto) throw { status: 400, message: 'Produto ' + item.produto_id + ' nao encontrado ou inativo' };
    if (produto.estoque < qtd) throw { status: 400, message: 'Estoque insuficiente para ' + produto.nome + ' (disponivel: ' + produto.estoque + ')' };

    // Adicionais
    const addonIds = Array.isArray(item.addons) ? item.addons : [];
    if (addonIds.length > 20) throw { status: 400, message: 'Maximo de 20 adicionais por item' };
    let addonTotal = 0;
    const addonSnapshots = [];
    for (const aid of addonIds) {
      const addon = db.prepare('SELECT * FROM product_addons WHERE id = ? AND product_id = ? AND ativo = 1').get(aid, produto.id);
      if (!addon) throw { status: 400, message: 'Adicional invalido para ' + produto.nome };
      addonTotal += addon.preco;
      addonSnapshots.push({ nome: addon.nome, preco: addon.preco });
    }
    if (item.observacao && String(item.observacao).length > 300) throw { status: 400, message: 'Observacao do item muito longa (max 300)' };
    const precoUnit = produto.preco + addonTotal;
    const sub = precoUnit * qtd;
    subtotal += sub;
    processados.push({ produto_id: produto.id, produto_nome: produto.nome, preco_unitario: precoUnit, quantidade: qtd, subtotal: sub, observacao: item.observacao || null, addons: addonSnapshots });
  }

  const pedido_minimo = Number(cfg.pedido_minimo || 0);
  if (pedido_minimo > 0 && subtotal < pedido_minimo) {
    throw { status: 400, message: 'Pedido minimo e R$ ' + pedido_minimo.toFixed(2).replace('.', ',') + '. Adicione mais itens.' };
  }

  let desconto = 0;
  let cupomAplicado = null;
  if (cupom_codigo) {
    const r = validarCupomDb(cupom_codigo, subtotal);
    if (!r.ok) throw { status: 400, message: r.erro };
    desconto = r.desconto;
    cupomAplicado = r.cupom;
  }

  let taxa = 0;
  if (tipo_entrega === 'entrega') {
    const taxa_fixa = Number(cfg.taxa_entrega_fixa || 5);
    if (endereco && endereco.bairro) {
      const zona = db.prepare("SELECT taxa FROM delivery_zones WHERE bairro = ? COLLATE NOCASE AND ativo = 1").get(endereco.bairro.trim());
      taxa = zona ? zona.taxa : taxa_fixa;
    } else {
      taxa = taxa_fixa;
    }
  }

  const total = Math.max(0, subtotal + taxa - desconto);

  const info = db.prepare(
    'INSERT INTO orders (cliente_id, status, total, taxa_entrega, desconto, forma_pagamento, tipo_entrega, ' +
    'endereco_rua, endereco_numero, endereco_bairro, endereco_cidade, endereco_cep, endereco_complemento, observacao) ' +
    "VALUES (?, 'PENDENTE', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
  ).run(cliente_id, total, taxa, desconto, forma_pagamento, tipo_entrega, endereco?.rua || null, endereco?.numero || null, endereco?.bairro || null, endereco?.cidade || null, endereco?.cep || null, endereco?.complemento || null, observacao || null);

  const pedido_id = info.lastInsertRowid;
  const stmtItem = db.prepare('INSERT INTO order_items (pedido_id, produto_id, produto_nome, preco_unitario, quantidade, subtotal, observacao) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const stmtEstoque = db.prepare('UPDATE products SET estoque = estoque - ? WHERE id = ?');
  const stmtItemAddon = db.prepare('INSERT INTO order_item_addons (order_item_id, addon_nome, preco_unitario) VALUES (?, ?, ?)');
  for (const it of processados) {
    const itemInfo = stmtItem.run(pedido_id, it.produto_id, it.produto_nome, it.preco_unitario, it.quantidade, it.subtotal, it.observacao);
    const order_item_id = itemInfo.lastInsertRowid;
    for (const ad of (it.addons || [])) {
      stmtItemAddon.run(order_item_id, ad.nome, ad.preco);
    }
    stmtEstoque.run(it.quantidade, it.produto_id);
  }
  if (cupomAplicado) db.prepare('UPDATE coupons SET usos_atuais = usos_atuais + 1 WHERE id = ?').run(cupomAplicado.id);
  return pedido_id;
});

function buscarCompleto(id) {
  const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
  if (!pedido) return null;
  const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id = ?').all(id);
  for (const it of itens) {
    it.addons = db.prepare('SELECT * FROM order_item_addons WHERE order_item_id = ?').all(it.id);
  }
  const cliente = db.prepare('SELECT nome, email, telefone FROM users WHERE id = ?').get(pedido.cliente_id);
  return Object.assign({}, pedido, { itens, cliente });
}

export function criar(req, res, next) {
  try {
    const user = db.prepare('SELECT role, email_verificado FROM users WHERE id = ?').get(req.user.id);
    if (!user) return res.status(401).json({ erro: 'Usuario nao encontrado' });
    if (user.role !== 'admin' && !user.email_verificado) {
      return res.status(403).json({
        erro: 'Confirme seu email antes de fazer pedidos. Verifique sua caixa de entrada ou reenvie o link.',
        code: 'EMAIL_NOT_VERIFIED'
      });
    }
    res.status(201).json({ pedido: buscarCompleto(criarPedidoTx(req.user.id, req.body || {})) });
  } catch (err) {
    if (err.status) return res.status(err.status).json({ erro: err.message });
    next(err);
  }
}

export function listarMeus(req, res) {
  res.json({ pedidos: db.prepare('SELECT * FROM orders WHERE cliente_id = ? ORDER BY criado_em DESC').all(req.user.id) });
}

export function buscarPorId(req, res) {
  const pedido = buscarCompleto(req.params.id);
  if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
  if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
  res.json({ pedido });
}

export function listarTodos(req, res) {
  const pagina = Math.max(1, Number(req.query.pagina) || 1);
  const porPagina = Math.min(500, Math.max(1, Number(req.query.por_pagina) || 20));
  const offset = (pagina - 1) * porPagina;
  const { status } = req.query;
  let whereSql = '';
  const params = [];
  if (status) { whereSql = ' WHERE o.status = ?'; params.push(status); }
  const total = db.prepare('SELECT COUNT(*) as t FROM orders o' + whereSql).get(...params).t;
  const pedidos = db.prepare(
    'SELECT o.*, u.nome AS cliente_nome FROM orders o LEFT JOIN users u ON u.id = o.cliente_id' +
    whereSql + ' ORDER BY o.criado_em DESC LIMIT ? OFFSET ?'
  ).all(...params, porPagina, offset);

  // Enriquecer pedidos com itens (kanban + cozinha)
  if (pedidos.length > 0) {
    const ids = pedidos.map(p => p.id);
    const placeholders = ids.map(() => '?').join(',');
    const itens = db.prepare('SELECT * FROM order_items WHERE pedido_id IN (' + placeholders + ')').all(...ids);

    // Addons dos itens
    const itemIds = itens.map(it => it.id);
    if (itemIds.length > 0) {
      const itemPh = itemIds.map(() => '?').join(',');
      const addons = db.prepare('SELECT * FROM order_item_addons WHERE order_item_id IN (' + itemPh + ')').all(...itemIds);
      const addonsPorItem = {};
      for (const a of addons) {
        if (!addonsPorItem[a.order_item_id]) addonsPorItem[a.order_item_id] = [];
        addonsPorItem[a.order_item_id].push(a);
      }
      for (const it of itens) it.addons = addonsPorItem[it.id] || [];
    }

    const itensPorPedido = {};
    for (const it of itens) {
      if (!itensPorPedido[it.pedido_id]) itensPorPedido[it.pedido_id] = [];
      itensPorPedido[it.pedido_id].push(it);
    }
    for (const p of pedidos) p.itens = itensPorPedido[p.id] || [];
  }
  res.json({ pedidos, total, pagina, por_pagina: porPagina, total_paginas: Math.max(1, Math.ceil(total / porPagina)) });
}

export function atualizarStatus(req, res, next) {
  try {
    const { id } = req.params;
    const { status } = req.body || {};
    if (!STATUS_VALIDOS.includes(status)) return res.status(400).json({ erro: 'Status invalido' });
    const pedido = db.prepare('SELECT id, cliente_id FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run(status, id);
    let cupons_fidelidade = [];
    if (status === 'ENTREGUE') cupons_fidelidade = verificarFidelidade(pedido.cliente_id);
    res.json({ id: Number(id), status, cupons_fidelidade });
  } catch (err) { next(err); }
}

export function cancelar(req, res, next) {
  try {
    const { id } = req.params;
    const pedido = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
    if (!pedido) return res.status(404).json({ erro: 'Pedido nao encontrado' });
    if (req.user.role !== 'admin' && pedido.cliente_id !== req.user.id) return res.status(403).json({ erro: 'Acesso negado' });
    if (['ENTREGUE','CANCELADO','SAIU_ENTREGA'].includes(pedido.status)) return res.status(400).json({ erro: 'Pedido nao pode ser cancelado neste status' });
    const tx = db.transaction(() => {
      const itens = db.prepare('SELECT produto_id, quantidade FROM order_items WHERE pedido_id = ?').all(id);
      const stmt = db.prepare('UPDATE products SET estoque = estoque + ? WHERE id = ? AND ativo = 1');
      for (const it of itens) if (it.produto_id) stmt.run(it.quantidade, it.produto_id);
      db.prepare('UPDATE orders SET status = ?, atualizado_em = CURRENT_TIMESTAMP WHERE id = ?').run('CANCELADO', id);
    });
    tx();
    res.json({ id: Number(id), status: 'CANCELADO' });
  } catch (err) { next(err); }
}