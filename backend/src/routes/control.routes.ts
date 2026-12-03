import { Router } from 'express';
import { ControlController } from '../controllers/control.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new ControlController();

router.use(authenticateJWT);

// GET /api/v1/controles/mes
router.get('/mes', controller.getControlesMes);
// POST /api/v1/controles/programar
router.post('/programar', requireRole(['TITULAR', 'ADMIN']), controller.crearControlProgramado);
// GET /api/v1/controles/historial
router.get('/historial', controller.getHistorialResultados);
// POST /api/v1/controles/resultado
router.post('/resultado', requireRole(['TITULAR', 'ADMIN']), controller.crearResultado);
// GET /api/v1/controles/resumen-consulta
router.get('/resumen-consulta', controller.getResumenConsultaMedica);

export default router;
