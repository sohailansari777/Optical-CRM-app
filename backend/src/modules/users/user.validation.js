import { z } from 'zod';

export const sendStaffEmailOtpSchema = z.object({
  email: z.string().trim().email('Valid email is required').toLowerCase(),
  name: z.string().trim().max(100).optional().default(''),
});

export const verifyStaffEmailOtpSchema = z.object({
  email: z.string().trim().email('Valid email is required').toLowerCase(),
  otp: z
    .string()
    .trim()
    .regex(/^\d{6}$/, 'Enter the 6-digit verification code'),
});

export const createUserSchema = z.object({
  name: z.string().trim().min(2, 'Name must be at least 2 characters').max(100),
  email: z.string().trim().email('Valid email is required').toLowerCase(),
  password: z
    .string()
    .min(8, 'Password must be at least 8 characters')
    .max(128)
    .regex(/[A-Z]/, 'Must contain at least one uppercase letter')
    .regex(/[a-z]/, 'Must contain at least one lowercase letter')
    .regex(/[0-9]/, 'Must contain at least one number')
    .optional(),
  firebaseUid: z.string().trim().min(1).optional(),
  role: z.enum(['manager', 'staff']).default('staff'),
  mobile: z.string().trim().max(30).optional().default(''),
  emailVerificationToken: z.string().trim().min(1).optional(),
});


export const updateProfileSchema = z.object({
  name: z.string().trim().min(2).max(100).optional(),
  mobile: z.string().trim().max(30).optional(),
});

export const updateUserStatusSchema = z.object({
  isActive: z.boolean({ required_error: 'isActive boolean flag is required' }),
});

export const changePasswordSchema = z.object({
  currentPassword: z.string().min(1, 'Current password is required'),
  newPassword: z
    .string()
    .min(8, 'New password must be at least 8 characters')
    .max(128)
    .regex(/[A-Z]/, 'Must contain at least one uppercase letter')
    .regex(/[a-z]/, 'Must contain at least one lowercase letter')
    .regex(/[0-9]/, 'Must contain at least one number'),
});

export default {
  sendStaffEmailOtpSchema,
  verifyStaffEmailOtpSchema,
  createUserSchema,
  updateProfileSchema,
  updateUserStatusSchema,
  changePasswordSchema,
};
