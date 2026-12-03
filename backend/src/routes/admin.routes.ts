import { Router } from 'express';
import { AdminController } from '../controllers/admin.controller';
import { DataMartController } from '../controllers/datamart.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { requireRole } from '../middlewares/role.middleware';

const router = Router();
const controller = new AdminController();
const datamartController = new DataMartController();

router.use(authenticateJWT);
router.use(requireRole(['ADMIN']));

// GET /api/v1/admin/stats
router.get('/stats', controller.getStats);
// GET /api/v1/admin/usuarios
router.get('/usuarios', controller.getUsuarios);
// GET /api/v1/admin/titulares
router.get('/titulares', controller.getTitulares);
// GET /api/v1/admin/titulares/:personaId/metas
router.get('/titulares/:personaId/metas', controller.getMetasTitular);
// PUT /api/v1/admin/titulares/:personaId/metas
router.put('/titulares/:personaId/metas', controller.actualizarMetasTitular);
// POST /api/v1/admin/usuarios
router.post('/usuarios', controller.crearUsuario);
// PUT /api/v1/admin/usuarios/:id
router.put('/usuarios/:id', controller.actualizarUsuario);
// PATCH /api/v1/admin/usuarios/:id/toggle-activo
router.patch('/usuarios/:id/toggle-activo', controller.toggleActivoUsuario);
// DELETE /api/v1/admin/usuarios/:id
router.delete('/usuarios/:id', controller.eliminarUsuario);
// GET /api/v1/admin/reportes/actividad
router.get('/reportes/actividad', controller.getReporteActividad);
// GET /api/v1/admin/reportes/social
router.get('/reportes/social', controller.getReporteSocial);
// GET /api/v1/admin/reportes/cardio
router.get('/reportes/cardio', controller.getReporteCardio);

// POST /api/v1/admin/datamart/refresh
router.post('/datamart/refresh', datamartController.refresh);
// GET /api/v1/admin/datamart/refresh/:runId
router.get('/datamart/refresh/:runId', datamartController.status);

// GET /api/v1/admin/reglas
router.get('/reglas', controller.getReglas);
// PATCH /api/v1/admin/reglas/:id/toggle
router.patch('/reglas/:id/toggle', controller.toggleRegla);
// GET /api/v1/admin/ejecuciones
router.get('/ejecuciones', controller.getEjecuciones);

// GET /api/v1/admin/ubicaciones
router.get('/ubicaciones', controller.getUbicaciones);
// GET /api/v1/admin/catalogos/logros
router.get('/catalogos/logros', controller.getCatalogoLogros);
// PATCH /api/v1/admin/catalogos/logros/:id/toggle
router.patch('/catalogos/logros/:id/toggle', controller.toggleCatalogoLogro);

export default router;
