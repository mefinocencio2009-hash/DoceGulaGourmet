import multer from 'multer';
import { randomBytes } from 'node:crypto';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { comprimirImagem } from '../utils/imagem.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
const UPLOAD_DIR = join(__dirname, '..', '..', 'public', 'img', 'uploads');

const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, UPLOAD_DIR),
  filename: (req, file, cb) => {
    const ext = extname(file.originalname).toLowerCase();
    const nome = randomBytes(16).toString('hex') + ext;
    cb(null, nome);
  }
});

const fileFilter = (req, file, cb) => {
  const permitidos = ['image/jpeg', 'image/png', 'image/webp'];
  if (!permitidos.includes(file.mimetype)) {
    return cb(new Error('Formato de imagem nao suportado. Use JPG, PNG ou WEBP.'));
  }
  cb(null, true);
};

export const uploadImagem = multer({
  storage,
  fileFilter,
  limits: { fileSize: 5 * 1024 * 1024 }
}).single('imagem');

// Middleware que comprime a imagem apos o multer salvar
export async function processarImagem(req, res, next) {
  if (!req.file) return next();
  try {
    const r = await comprimirImagem(req.file.path);
    console.log('Imagem comprimida: ' + r.original + ' -> ' + r.comprimido + ' bytes (' + r.reducao_pct + '% reducao)');
    next();
  } catch (err) {
    console.error('Erro ao comprimir imagem:', err.message);
    next(); // segue mesmo se falhar
  }
}