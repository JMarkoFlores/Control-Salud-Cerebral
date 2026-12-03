import { Router } from 'express';
import { DashboardController } from '../controllers/dashboard.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new DashboardController();

// GET /api/v1/dashboard/titular
router.get('/titular', authenticateJWT, requireRole(['TITULAR', 'ADMIN']), controller.getTitularDashboard);
// GET /api/v1/dashboard/acompanante
router.get('/acompanante', authenticateJWT, requireRole(['ADMIN']), controller.getAcompananteDashboard);

export default router;
