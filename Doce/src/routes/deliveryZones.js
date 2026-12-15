import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import {
  listarPublicas, listarTodas, criar, atualizar, toggleAtivo, deletar
} from '../controllers/deliveryZoneController.js';

const router = Router();

router.get('/bairros', listarPublicas);

router.get('/admin/todas', autenticar, autorizarAdmin, listarTodas);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;