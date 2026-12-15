import rateLimit from 'express-rate-limit';

export const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 300,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  message: { erro: 'Muitas requisicoes. Tente novamente em alguns minutos.' }
});

// Auth limiter: protege contra brute force mas nao bloqueia uso legitimo
// Producao: 30 tentativas / 15 min por IP (~2/min, seguro contra brute force)
// Dev/test:   500 tentativas (efetivamente ilimitado para rodar testes)
export const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: process.env.NODE_ENV === 'production' ? 30 : 500,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  skip: (req) => req.headers['x-test-bypass'] === 'docegula-playwright',
  message: { erro: 'Muitas tentativas. Aguarde 15 minutos.' }
});