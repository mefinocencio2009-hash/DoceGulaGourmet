import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import {
  listarAtivas, listarTodas, criar, atualizar, toggleAtivo, deletar
} from '../controllers/categoryController.js';

const router = Router();

router.get('/', listarAtivas);

router.get('/todas', autenticar, autorizarAdmin, listarTodas);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;