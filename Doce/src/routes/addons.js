import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { atualizar, toggleAtivo, deletar } from '../controllers/addonController.js';

const router = Router();
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;