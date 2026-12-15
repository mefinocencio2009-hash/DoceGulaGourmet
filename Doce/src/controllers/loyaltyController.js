import db from '../config/db.js';
import { randomBytes } from 'node:crypto';

const TAMANHO_MARCO = 100;
const VALOR_CUPOM = 15;
const MINIMO_COMPRA_CUPOM = 30;

function gerarCodigoCupom(userId, marco) {
  const sufixo = randomBytes(3).toString('hex').toUpperCase();
  return 'FID-' + userId + '-' + marco + '-' + sufixo;
}

export function verificarFidelidade(userId) {
  const totalGasto = db.prepare(
    "SELECT COALESCE(SUM(total), 0) as total FROM orders WHERE cliente_id = ? AND status = 'ENTREGUE'"
  ).get(userId).total;

  const marcosConquistados = Math.floor(totalGasto / TAMANHO_MARCO) * TAMANHO_MARCO;
  if (marcosConquistados === 0) return [];

  const resgatados = db.prepare('SELECT marco FROM loyalty_rewards WHERE user_id = ?').all(userId).map(r => r.marco);
  const novosCupons = [];

  for (let marco = TAMANHO_MARCO; marco <= marcosConquistados; marco += TAMANHO_MARCO) {
    if (resgatados.includes(marco)) continue;
    const codigo = gerarCodigoCupom(userId, marco);
    db.prepare('INSERT INTO coupons (codigo, tipo, valor, minimo_compra, ativo) VALUES (?, ?, ?, ?, 1)')
      .run(codigo, 'fixo', VALOR_CUPOM, MINIMO_COMPRA_CUPOM);
    db.prepare('INSERT INTO loyalty_rewards (user_id, marco, cupom_codigo) VALUES (?, ?, ?)')
      .run(userId, marco, codigo);
    novosCupons.push({ codigo, marco });
  }
  return novosCupons;
}

export function fidelidadeCliente(req, res) {
  const userId = req.user.id;
  const totalGasto = db.prepare(
    "SELECT COALESCE(SUM(total), 0) as total FROM orders WHERE cliente_id = ? AND status = 'ENTREGUE'"
  ).get(userId).total;

  const marcosConquistados = Math.floor(totalGasto / TAMANHO_MARCO) * TAMANHO_MARCO;
  const proximoMarco = marcosConquistados + TAMANHO_MARCO;
  const quantoFalta = Math.max(0, proximoMarco - totalGasto);

  const cupons = db.prepare(
    'SELECT lr.marco, lr.cupom_codigo, lr.criado_em, c.ativo, c.valor, c.minimo_compra ' +
    'FROM loyalty_rewards lr JOIN coupons c ON c.codigo = lr.cupom_codigo ' +
    'WHERE lr.user_id = ? ORDER BY lr.marco DESC'
  ).all(userId);

  res.json({
    total_gasto: totalGasto,
    marcos_conquistados: marcosConquistados,
    proximo_marco: proximoMarco,
    quanto_falta: quantoFalta,
    regra: { marco: TAMANHO_MARCO, valor_cupom: VALOR_CUPOM, minimo_compra: MINIMO_COMPRA_CUPOM },
    cupons
  });
}