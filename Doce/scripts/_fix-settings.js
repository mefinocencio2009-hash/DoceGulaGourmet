import 'dotenv/config';
import db from '../src/config/db.js';

const defaults = {
  promo_ativo: '0',
  promo_titulo: 'Promocao do dia',
  promo_subtitulo: 'Confira a oferta especial de hoje!',
  promo_cor: 'primaria',
  sobre_ativo: '0',
  sobre_titulo: 'Sobre a Doce Gula',
  sobre_texto: 'Lanches e doces artesanais feitos com carinho. Ingredientes frescos, receitas de familia.'
};

let inserted = 0;
for (const [k, v] of Object.entries(defaults)) {
  const r = db.prepare('INSERT OR IGNORE INTO settings (key, value) VALUES (?, ?)').run(k, v);
  if (r.changes > 0) inserted++;
}
console.log('Settings defaults: ' + inserted + ' inseridos (de ' + Object.keys(defaults).length + ' totais)');