import { Router } from 'express';
import { AlertaController } from '../controllers/alerta.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new AlertaController();

router.use(authenticateJWT);

// GET /api/v1/alertas/mis-alertas
router.get('/mis-alertas', controller.getMisAlertas);
// GET /api/v1/alertas/conteo-pendientes
router.get('/conteo-pendientes', controller.getConteoPendientes);
// PATCH /api/v1/alertas/:id/atendida
router.patch('/:id/atendida', controller.marcarAtendida);
// POST /api/v1/alertas/ejecutar-motor
router.post('/ejecutar-motor', requireRole(['ADMIN']), controller.ejecutarMotor);

export default router;
