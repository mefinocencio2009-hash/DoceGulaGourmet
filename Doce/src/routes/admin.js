import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import { kpis, vendasPorDia, topProdutos, vendasPorCategoria } from '../controllers/statsController.js';

const router = Router();

router.use(autenticar, autorizarAdmin);

router.get('/stats/kpis', kpis);
router.get('/stats/vendas-por-dia', vendasPorDia);
router.get('/stats/top-produtos', topProdutos);
router.get('/stats/por-categoria', vendasPorCategoria);

export default router;