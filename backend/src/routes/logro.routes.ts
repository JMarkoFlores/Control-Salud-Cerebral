import { Router } from 'express';
import { LogroController } from '../controllers/logro.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';

const router = Router();
const controller = new LogroController();

router.use(authenticateJWT);

// GET /api/v1/logros/mis-logros
router.get('/mis-logros', controller.getMisLogros);

export default router;
