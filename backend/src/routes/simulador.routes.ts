import { Router } from 'express';
import { SimuladorController } from '../controllers/simulador.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';

const router = Router();
const controller = new SimuladorController();

router.use(authenticateJWT);

// POST /api/v1/simulador/calcular
router.post('/calcular', controller.calcular);
// POST /api/v1/simulador/guardar
router.post('/guardar', controller.guardar);
// GET /api/v1/simulador/historial
router.get('/historial', controller.getHistorial);

export default router;
