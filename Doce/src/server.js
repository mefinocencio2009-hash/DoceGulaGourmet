import 'dotenv/config';
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import './config/db.js';
import { globalLimiter } from './middleware/rateLimit.js';
import { notFound, errorHandler } from './middleware/errorHandler.js';
import authRoutes from './routes/auth.js';
import categoryRoutes from './routes/categories.js';
import productRoutes from './routes/products.js';
import orderRoutes from './routes/orders.js';
import adminRoutes from './routes/admin.js';
import addressRoutes from './routes/addresses.js';
import couponRoutes from './routes/coupons.js';
import loyaltyRoutes from './routes/loyalty.js';
import configRoutes from './routes/config.js';
import addonRoutes from './routes/addons.js';
import deliveryZoneRoutes from './routes/deliveryZones.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3000;
if (process.env.NODE_ENV === 'production') app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'", 'https://cdn.jsdelivr.net'],
      scriptSrcAttr: ["'unsafe-inline'"],
      styleSrc: ["'self'", "'unsafe-inline'", 'fonts.googleapis.com'],
      fontSrc: ["'self'", 'fonts.gstatic.com'],
      imgSrc: ["'self'", 'data:', 'https:'],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"]
    }
  },
  strictTransportSecurity: process.env.NODE_ENV === 'production'
    ? { maxAge: 15552000, includeSubDomains: true, preload: false }
    : false
}));
app.use(cors({ origin: process.env.NODE_ENV === 'production' ? ['https://docegula.com.br'] : true, credentials: true }));
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/api', globalLimiter);
app.use('/api/auth', authRoutes);
app.use('/api/categorias', categoryRoutes);
app.use('/api/produtos', productRoutes);
app.use('/api/pedidos', orderRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/enderecos', addressRoutes);
app.use('/api/cupons', couponRoutes);
app.use('/api/fidelidade', loyaltyRoutes);
app.use('/api/config', configRoutes);
app.use('/api/addons', addonRoutes);
app.use('/api/entregas', deliveryZoneRoutes);

app.use(express.static(join(__dirname, '..', 'public')));
app.get('/api/health', (req, res) => res.json({ status: 'ok', servico: 'Doce Gula API', versao: '1.0.0' }));
app.get('/admin', (req, res) => res.redirect('/admin/'));

// 404: tudo que nao foi servido ate aqui (HTML, CSS, JS, imagens)
app.use((req, res, next) => {
  if (req.method === 'GET' && !req.path.startsWith('/api/')) {
    return res.status(404).sendFile(join(__dirname, '..', 'public', '404.html'));
  }
  next();
});

app.use('/api', notFound);
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`Doce Gula API rodando em http://localhost:${PORT}`);
  console.log(`Admin: http://localhost:${PORT}/admin/`);
});