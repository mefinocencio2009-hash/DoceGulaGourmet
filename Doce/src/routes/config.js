import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { publicas, todas, atualizar } from '../controllers/settingsController.js';

const router = Router();
router.get('/publica', publicas);
router.get('/', autenticar, autorizarAdmin, todas);
router.put('/', autenticar, autorizarAdmin, atualizar);

export default router;