import { Router } from 'express';
import { userController } from './user.controller.js';
import {
  sendStaffEmailOtpSchema,
  verifyStaffEmailOtpSchema,
  createUserSchema,
  updateProfileSchema,
  updateUserStatusSchema,
  changePasswordSchema,
} from './user.validation.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { authorize } from '../../middlewares/authorize.js';
import { validateRequest } from '../../middlewares/validate-request.js';

const router = Router();

// All user management routes require valid authentication
router.use(authenticate);

// Profile & password management for current authenticated user
router.patch('/profile', validateRequest(updateProfileSchema), userController.updateProfile);
router.post('/change-password', validateRequest(changePasswordSchema), userController.changePassword);

// Team member email verification & creation (accessible by Owner and Manager)
router.post(
  '/send-email-otp',
  authorize(['owner', 'manager']),
  validateRequest(sendStaffEmailOtpSchema),
  userController.sendEmailOtp
);
router.post(
  '/verify-email-otp',
  authorize(['owner', 'manager']),
  validateRequest(verifyStaffEmailOtpSchema),
  userController.verifyEmailOtp
);
router.get('/', authorize(['owner', 'manager']), userController.listUsers);
router.post('/', authorize(['owner', 'manager']), validateRequest(createUserSchema), userController.createUser);
router.get('/:id', authorize(['owner', 'manager']), userController.getUser);

// Account status changes (strictly restricted to Shop Owner)
router.patch(
  '/:id/status',
  authorize(['owner']),
  validateRequest(updateUserStatusSchema),
  userController.updateUserStatus
);

export default router;
