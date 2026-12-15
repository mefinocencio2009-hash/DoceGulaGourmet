import db from '../config/db.js';

export function kpis(req, res) {
  const periodo = req.query.periodo || 'hoje';
  let whereDate;
  if (periodo === 'hoje') whereDate = "date(criado_em) = date('now','localtime')";
  else if (periodo === '7d') whereDate = "criado_em >= date('now','localtime','-7 days')";
  else if (periodo === '30d') whereDate = "criado_em >= date('now','localtime','-30 days')";
  else whereDate = "date(criado_em) = date('now','localtime')";

  const total = db.prepare(
    "SELECT COUNT(*) as total, COALESCE(SUM(total), 0) as faturamento FROM orders WHERE " + whereDate + " AND status <> 'CANCELADO'"
  ).get();
  const andamento = db.prepare(
    "SELECT COUNT(*) as total FROM orders WHERE status IN ('PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO','SAIU_ENTREGA')"
  ).get();
  res.json({
    pedidos_hoje: total.total,
    faturamento_hoje: total.faturamento,
    ticket_medio: total.total > 0 ? total.faturamento / total.total : 0,
    em_andamento: andamento.total,
    periodo
  });
}

export function vendasPorDia(req, res) {
  const dias = Math.min(Number(req.query.dias) || 7, 90);
  const rows = db.prepare(
    "SELECT date(criado_em) as dia, COUNT(*) as pedidos, COALESCE(SUM(total),0) as faturamento " +
    "FROM orders WHERE status <> 'CANCELADO' AND criado_em >= date('now','localtime','-' || ? || ' days') " +
    "GROUP BY date(criado_em) ORDER BY dia"
  ).all(dias);
  res.json({ dias: rows });
}

export function topProdutos(req, res) {
  const limit = Math.min(Number(req.query.limit) || 5, 20);
  const rows = db.prepare(
    "SELECT oi.produto_nome as nome, SUM(oi.quantidade) as quantidade, SUM(oi.subtotal) as total " +
    "FROM order_items oi JOIN orders o ON o.id = oi.pedido_id " +
    "WHERE o.status <> 'CANCELADO' GROUP BY oi.produto_nome ORDER BY quantidade DESC LIMIT ?"
  ).all(limit);
  res.json({ produtos: rows });
}

export function vendasPorCategoria(req, res) {
  const rows = db.prepare(
    "SELECT COALESCE(c.nome, 'Sem categoria') as categoria, COALESCE(SUM(oi.subtotal),0) as total " +
    "FROM order_items oi JOIN orders o ON o.id = oi.pedido_id " +
    "LEFT JOIN products p ON p.id = oi.produto_id LEFT JOIN categories c ON c.id = p.categoria_id " +
    "WHERE o.status <> 'CANCELADO' GROUP BY c.nome"
  ).all();
  res.json({ categorias: rows });
}