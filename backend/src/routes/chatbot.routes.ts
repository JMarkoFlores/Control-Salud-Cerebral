import { Router } from 'express';
import { ChatbotController } from '../controllers/chatbot.controller';
import { authenticateJWT } from '../middlewares/auth.middleware';
import { chatbotLimiter } from '../middlewares/rateLimit.middleware';

const router = Router();
const controller = new ChatbotController();

router.use(authenticateJWT);

// POST /api/v1/chatbot/preguntar
router.post('/preguntar', chatbotLimiter, controller.preguntar);

export default router;
