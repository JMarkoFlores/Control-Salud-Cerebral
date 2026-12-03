import { Router } from 'express';
import { HabitoController } from '../controllers/habito.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new HabitoController();

router.use(authenticateJWT);

// GET /api/v1/habitos/metas
router.get('/metas', controller.getMetas);
// POST /api/v1/habitos/metas
router.post('/metas', requireRole(['ADMIN']), controller.guardarMeta);

// GET /api/v1/habitos/fisica
router.get('/fisica', controller.getSesionesFisicas);
// POST /api/v1/habitos/fisica
router.post('/fisica', requireRole(['TITULAR', 'ADMIN']), controller.crearSesionFisica);
// PATCH /api/v1/habitos/fisica/:id/anular
router.patch('/fisica/:id/anular', requireRole(['TITULAR', 'ADMIN']), controller.anularSesionFisica);

// GET /api/v1/habitos/social
router.get('/social', controller.getContactosSociales);
// POST /api/v1/habitos/social
router.post('/social', requireRole(['TITULAR', 'ADMIN']), controller.crearContactoSocial);
// PATCH /api/v1/habitos/social/:id/anular
router.patch('/social/:id/anular', requireRole(['TITULAR', 'ADMIN']), controller.anularContactoSocial);

// GET /api/v1/habitos/confirmacion/semana
router.get('/confirmacion/semana', controller.getPanelConfirmacionSemana);
// POST /api/v1/habitos/confirmacion
router.post('/confirmacion', requireRole(['TITULAR', 'ADMIN']), controller.confirmarDia);

export default router;
