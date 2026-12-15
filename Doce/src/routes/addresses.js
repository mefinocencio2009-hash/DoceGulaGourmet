import { Router } from 'express';
import { autenticar } from '../middleware/auth.js';
import { listar, criar, atualizar, deletar, definirPadrao } from '../controllers/addressController.js';

const router = Router();
router.use(autenticar);
router.get('/', listar);
router.post('/', criar);
router.put('/:id', atualizar);
router.patch('/:id/padrao', definirPadrao);
router.delete('/:id', deletar);

export default router;