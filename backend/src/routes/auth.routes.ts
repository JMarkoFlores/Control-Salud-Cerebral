import { Router } from 'express';
import { AuthController } from '../controllers/auth.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';
import { authLimiter } from '../middlewares/rateLimit.middleware';

const router = Router();
const controller = new AuthController();

// POST /api/v1/auth/login
router.post('/login', authLimiter, controller.login);
// POST /api/v1/auth/demo-login
router.post('/demo-login', authLimiter, controller.demoLogin);
// POST /api/v1/auth/registro
router.post('/registro', authLimiter, controller.registro);
// GET /api/v1/auth/me
router.get('/me', authenticateJWT, controller.me);
// PUT /api/v1/auth/cambiar-password
router.put('/cambiar-password', authenticateJWT, controller.cambiarPassword);

// Gestión de acompañantes autorizados por el titular
// GET /api/v1/auth/acompanantes
router.get('/acompanantes', authenticateJWT, requireRole(['TITULAR']), controller.getAcompanantes);
// POST /api/v1/auth/acompanantes
router.post('/acompanantes', authenticateJWT, requireRole(['TITULAR']), controller.crearAcompanante);
// PATCH /api/v1/auth/acompanantes/:cuentaId/autorizado
router.patch('/acompanantes/:cuentaId/autorizado', authenticateJWT, requireRole(['TITULAR']), controller.toggleAcompanante);

export default router;
