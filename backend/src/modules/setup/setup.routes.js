import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { setupController } from './setup.controller.js';
import { setupOwnerSchema } from './setup.validation.js';
import { validateRequest } from '../../middlewares/validate-request.js';

const router = Router();

// Strict rate-limiting for setup attempts: 10 requests per 15 minutes window
const setupLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 10,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    success: false,
    error: {
      code: 'RATE_LIMITED',
      message: 'Too many setup requests. Please wait a few minutes before trying again.',
    },
  },
});

router.get('/status', setupController.getStatus);
router.post('/owner', setupLimiter, validateRequest(setupOwnerSchema), setupController.initializeOwner);

export default router;
