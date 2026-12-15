import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { criar, listarMeus, buscarPorId, listarTodos, atualizarStatus, cancelar } from '../controllers/orderController.js';

const router = Router();

router.post('/', autenticar, criar);
router.get('/meus', autenticar, listarMeus);
router.get('/', autenticar, autorizarAdmin, listarTodos);
router.get('/:id', autenticar, buscarPorId);
router.patch('/:id/status', autenticar, autorizarAdmin, atualizarStatus);
router.patch('/:id/cancelar', autenticar, cancelar);

export default router;