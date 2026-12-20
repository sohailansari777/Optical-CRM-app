import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import env from '../../config/env.js';
import { authController } from './auth.controller.js';
import {
  loginSchema,
  registerSchema,
  refreshSchema,
  logoutSchema,
  firebaseAuthSchema,
  googleAuthSchema,
  forgotPasswordSchema,
  verifyResetOtpSchema,
  resetPasswordSchema,
} from './auth.validation.js';
import { validateRequest } from '../../middlewares/validate-request.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { verifyTurnstile } from '../../middlewares/verify-turnstile.js';

const router = Router();

// Strict rate-limiting for login, registration, and password reset to mitigate brute-force
const authRateLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: env.NODE_ENV === 'test' ? 1000 : 20, // 20 requests per 15 minutes in production
  standardHeaders: true,
  legacyHeaders: false,

  message: {
    success: false,
    error: {
      code: 'RATE_LIMITED',
      message: 'Too many authentication attempts. Please try again after 15 minutes.',
    },
  },
});

router.post('/register', authRateLimiter, verifyTurnstile, validateRequest(registerSchema), authController.register);
router.post('/login', authRateLimiter, verifyTurnstile, validateRequest(loginSchema), authController.login);
router.post('/firebase', authRateLimiter, validateRequest(firebaseAuthSchema), authController.firebaseLogin);
router.post('/google', authRateLimiter, verifyTurnstile, validateRequest(googleAuthSchema), authController.googleLogin);
router.post('/forgot-password', authRateLimiter, verifyTurnstile, validateRequest(forgotPasswordSchema), authController.forgotPassword);
router.post('/verify-reset-otp', authRateLimiter, validateRequest(verifyResetOtpSchema), authController.verifyResetOtp);
router.post('/reset-password', authRateLimiter, verifyTurnstile, validateRequest(resetPasswordSchema), authController.resetPassword);
router.post('/refresh', authRateLimiter, validateRequest(refreshSchema), authController.refresh);

router.post('/logout', validateRequest(logoutSchema), authController.logout);
router.post('/logout-all', authenticate, authController.logoutAll);
router.get('/me', authenticate, authController.getMe);

export default router;
