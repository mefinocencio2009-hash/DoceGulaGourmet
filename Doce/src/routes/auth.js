import { Router } from 'express';
import {
  registrar, login, refresh, logout, me, trocarSenha, trocarEmail,
  verificarEmail, reenviarVerificacao, esqueciSenha, resetarSenha
} from '../controllers/authController.js';
import { autenticar } from '../middleware/auth.js';
import { authLimiter } from '../middleware/rateLimit.js';

const router = Router();
router.post('/register', authLimiter, registrar);
router.post('/login', authLimiter, login);
router.post('/refresh', refresh);
router.post('/logout', logout);
router.get('/me', autenticar, me);
router.patch('/senha', autenticar, trocarSenha);
router.patch('/email', autenticar, trocarEmail);

// Novos
router.post('/verificar-email', verificarEmail);
router.post('/reenviar-verificacao', autenticar, reenviarVerificacao);
router.post('/esqueci-senha', authLimiter, esqueciSenha);
router.post('/resetar-senha', authLimiter, resetarSenha);

export default router;