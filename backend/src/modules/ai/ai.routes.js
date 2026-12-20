import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import env from '../../config/env.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { authorize } from '../../middlewares/authorize.js';
import { validateRequest } from '../../middlewares/validate-request.js';
import { aiController } from './ai.controller.js';
import { aiChatSchema, updateAiConfigSchema } from './ai.validation.js';

const router = Router();

const aiRateLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: env.NODE_ENV === 'test' ? 1000 : 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    success: false,
    error: {
      code: 'RATE_LIMITED',
      message: 'Too many AI messages. Please wait a minute before trying again.',
    },
  },
});

router.use(authenticate);

// View AI configuration status (never returns raw key)
router.get('/config', authorize(['owner', 'manager', 'staff']), aiController.getConfig);

// Update or remove custom Gemini API key (strictly Owner only)
router.put(
  '/config',
  authorize(['owner']),
  validateRequest(updateAiConfigSchema),
  aiController.updateConfig
);
router.delete('/config', authorize(['owner']), aiController.clearConfig);

// Low-token AI chat grounded in live shop data
router.post(
  '/chat',
  authorize(['owner', 'manager', 'staff']),
  aiRateLimiter,
  validateRequest(aiChatSchema),
  aiController.chat
);

export default router;
