import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { uploadImagem, processarImagem } from '../middleware/upload.js';
import {
  listarAtivos, listarTodos, buscarPorId, criar, atualizar, deletar, toggleAtivo, ajustarEstoque, maisPedidos
} from '../controllers/productController.js';
import { listarPublicos as listarAddonsPublicos, listarAdmin as listarAddonsAdmin, criar as criarAddon } from '../controllers/addonController.js';

const router = Router();

router.get('/', listarAtivos);
router.get('/mais-pedidos', maisPedidos);
router.get('/admin/todos', autenticar, autorizarAdmin, listarTodos);
router.get('/:id/addons', listarAddonsPublicos);
router.get('/:id/addons/admin', autenticar, autorizarAdmin, listarAddonsAdmin);
router.post('/:id/addons', autenticar, autorizarAdmin, criarAddon);
router.get('/:id', buscarPorId);

router.post('/', autenticar, autorizarAdmin, uploadImagem, processarImagem, criar);
router.put('/:id', autenticar, autorizarAdmin, uploadImagem, processarImagem, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.patch('/:id/estoque', autenticar, autorizarAdmin, ajustarEstoque);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;