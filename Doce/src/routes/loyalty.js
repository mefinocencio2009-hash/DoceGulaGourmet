import { Router } from 'express';
import { autenticar } from '../middleware/auth.js';
import { fidelidadeCliente } from '../controllers/loyaltyController.js';

const router = Router();
router.get('/', autenticar, fidelidadeCliente);

export default router;