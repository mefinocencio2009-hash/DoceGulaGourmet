import 'dotenv/config';
import db from '../src/config/db.js';

const horas = Number(process.argv[2]) || 12;
const limite = "datetime('now','-" + horas + " hours')";

const info = db.prepare(
  "UPDATE orders SET status = 'CANCELADO', atualizado_em = CURRENT_TIMESTAMP " +
  "WHERE status IN ('PENDENTE','CONFIRMADO','EM_PREPARO','PRONTO') " +
  "AND criado_em < " + limite
).run();

console.log('Pedidos antigos cancelados (' + horas + 'h+): ' + info.changes);