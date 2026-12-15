import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { validar, listar, criar, atualizar, toggleAtivo, deletar } from '../controllers/couponController.js';

const router = Router();
router.post('/validar', autenticar, validar);

router.get('/', autenticar, autorizarAdmin, listar);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;