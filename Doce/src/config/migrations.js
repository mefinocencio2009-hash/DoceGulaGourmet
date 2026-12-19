export function runMigrations(db) {
  const cols = db.prepare("PRAGMA table_info(users)").all().map(c => c.name);
  const tables = db.prepare("SELECT name FROM sqlite_master WHERE type='table'").all().map(t => t.name);

  if (!cols.includes('email_verificado')) {
    db.exec("ALTER TABLE users ADD COLUMN email_verificado INTEGER NOT NULL DEFAULT 1");
    console.log('Migration: coluna email_verificado adicionada');
  }
  if (!cols.includes('email_token')) {
    db.exec("ALTER TABLE users ADD COLUMN email_token TEXT");
    console.log('Migration: coluna email_token adicionada');
  }
  if (!cols.includes('reset_token')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_token TEXT");
    console.log('Migration: coluna reset_token adicionada');
  }
  if (!cols.includes('reset_expira_em')) {
    db.exec("ALTER TABLE users ADD COLUMN reset_expira_em DATETIME");
    console.log('Migration: coluna reset_expira_em adicionada');
  }

  if (!tables.includes('settings')) {
    db.exec("CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('tempo_entrega_min', '40')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('tempo_retirada_min', '15')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('pedido_minimo', '0')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('taxa_entrega_fixa', '5')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('whatsapp_loja', '5511999999999')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('nome_loja', 'Doce Gula')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('endereco_loja', 'Rua Exemplo, 123 - Centro, Sao Paulo - SP')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_ativo', '0')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_titulo', 'Promoçõ do dia')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_subtitulo', 'Confira a oferta especial de hoje!')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('promo_cor', 'primaria')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_ativo', '0')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_titulo', 'Sobre a Doce Gula')");
    db.exec("INSERT OR IGNORE INTO settings (key, value) VALUES ('sobre_texto', 'Lanches e doces artesanais feitos com carinho. Ingredientes frescos, receitas de famlia.')");
    console.log('Migration: tabela settings criada com defaults');
  }

  if (!tables.includes('product_addons')) {
    db.exec("CREATE TABLE product_addons (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "product_id INTEGER NOT NULL, " +
      "nome TEXT NOT NULL, " +
      "preco REAL NOT NULL DEFAULT 0 CHECK(preco >= 0), " +
      "ativo INTEGER NOT NULL DEFAULT 1, " +
      "ordem INTEGER NOT NULL DEFAULT 0, " +
      "FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE)");
    console.log('Migration: tabela product_addons criada');
  }
  if (!tables.includes('order_item_addons')) {
    db.exec("CREATE TABLE order_item_addons (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "order_item_id INTEGER NOT NULL, " +
      "addon_nome TEXT NOT NULL, " +
      "preco_unitario REAL NOT NULL DEFAULT 0, " +
      "FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE CASCADE)");
    console.log('Migration: tabela order_item_addons criada');
  }

  if (!tables.includes('delivery_zones')) {
    db.exec("CREATE TABLE delivery_zones (" +
      "id INTEGER PRIMARY KEY AUTOINCREMENT, " +
      "bairro TEXT NOT NULL UNIQUE, " +
      "taxa REAL NOT NULL CHECK(taxa >= 0), " +
      "tempo_extra_min INTEGER NOT NULL DEFAULT 0, " +
      "ativo INTEGER NOT NULL DEFAULT 1)");
    console.log('Migration: tabela delivery_zones criada');
  }
}