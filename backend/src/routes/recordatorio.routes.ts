import { Router } from 'express';
import { RecordatorioController } from '../controllers/recordatorio.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new RecordatorioController();

router.use(authenticateJWT);

// GET /api/v1/recordatorios
router.get('/', controller.getRecordatorios);
// POST /api/v1/recordatorios
router.post('/', requireRole(['TITULAR', 'ADMIN']), controller.crearRecordatorio);
// PATCH /api/v1/recordatorios/:id/estado
router.patch('/:id/estado', requireRole(['TITULAR', 'ADMIN']), controller.toggleEstado);
// DELETE /api/v1/recordatorios/:id
router.delete('/:id', requireRole(['TITULAR', 'ADMIN']), controller.eliminar);

export default router;
