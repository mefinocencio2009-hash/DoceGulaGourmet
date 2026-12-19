import 'dotenv/config';
import { copyFileSync, mkdirSync, existsSync, statSync, readdirSync, unlinkSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const dbPath = process.env.DB_PATH || join(__dirname, '..', 'database', 'docegula.db');
const backupDir = join(__dirname, '..', 'backups');

if (!existsSync(dbPath)) { console.error('DB nao existe:', dbPath); process.exit(1); }
if (!existsSync(backupDir)) mkdirSync(backupDir, { recursive: true });

const ts = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
const backupPath = join(backupDir, 'docegula-' + ts + '.db');
copyFileSync(dbPath, backupPath);

[dbPath + '-wal', dbPath + '-shm'].forEach(f => {
  if (existsSync(f)) {
    const suffix = f.substring(f.lastIndexOf('-'));
    try { copyFileSync(f, backupPath + suffix); } catch (e) {}
  }
});

const MAX_AGE_DAYS = 30;
const now = Date.now();
let removed = 0;
try {
  for (const f of readdirSync(backupDir)) {
    const full = join(backupDir, f);
    if (f.startsWith('docegula-') && (now - statSync(full).mtimeMs) > MAX_AGE_DAYS * 24 * 3600 * 1000) {
      unlinkSync(full);
      removed++;
    }
  }
} catch (e) {}

console.log('OK  backup criado:', backupPath);
console.log('    tamanho:', (statSync(backupPath).size / 1024).toFixed(1) + ' KB');
if (removed > 0) console.log('    backups antigos removidos (30d+):', removed);