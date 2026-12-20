import { z } from 'zod';

export const loginSchema = z.object({
  email: z.string().trim().email('Please provide a valid email address').toLowerCase(),
  password: z.string().min(1, 'Password is required'),
  cfTurnstileToken: z.string().trim().optional(),
});

export const refreshSchema = z.object({
  refreshToken: z.string().min(1, 'Refresh token is required'),
});

export const logoutSchema = z.object({
  refreshToken: z.string().optional(),
});

export const firebaseAuthSchema = z.object({
  idToken: z
    .string({ required_error: 'Firebase ID token is required' })
    .trim()
    .min(10, 'Firebase ID token must be at least 10 characters long'),
});

export const googleAuthSchema = z
  .object({
    idToken: z.string().trim().optional(),
    accessToken: z.string().trim().optional(),
    code: z.string().trim().optional(),
    redirectUri: z.string().trim().optional(),
    cfTurnstileToken: z.string().trim().optional(),
  })
  .refine(
    (data) => Boolean(data.idToken || data.accessToken || data.code),
    { message: 'A Google idToken, accessToken, or authorization code is required.' }
  );

export const forgotPasswordSchema = z.object({
  email: z
    .string({ required_error: 'Email address is required' })
    .trim()
    .email('Please provide a valid email address')
    .toLowerCase(),
  cfTurnstileToken: z.string().trim().optional(),
});

export const verifyResetOtpSchema = z.object({
  email: z
    .string({ required_error: 'Email address is required' })
    .trim()
    .email('Please provide a valid email address')
    .toLowerCase(),
  otp: z
    .string({ required_error: 'Verification code is required' })
    .trim()
    .regex(/^\d{6}$/, 'Verification code must be a 6-digit number'),
});

export const resetPasswordSchema = z.object({
  email: z
    .string({ required_error: 'Email address is required' })
    .trim()
    .email('Please provide a valid email address')
    .toLowerCase(),
  otp: z
    .string({ required_error: 'Verification code is required' })
    .trim()
    .regex(/^\d{6}$/, 'Verification code must be a 6-digit number'),
  newPassword: z
    .string({ required_error: 'New password is required' })
    .min(6, 'Password must be at least 6 characters'),
  cfTurnstileToken: z.string().trim().optional(),
});

export const registerSchema = z.object({
  fullName: z
    .string({ required_error: 'Full name is required' })
    .trim()
    .min(2, 'Full name must be at least 2 characters')
    .max(100, 'Full name cannot exceed 100 characters'),
  shopName: z
    .string({ required_error: 'Shop name is required' })
    .trim()
    .min(2, 'Shop name must be at least 2 characters')
    .max(100, 'Shop name cannot exceed 100 characters'),
  email: z
    .string({ required_error: 'Email address is required' })
    .trim()
    .email('Please provide a valid email address')
    .toLowerCase(),
  mobile: z.string().trim().optional().default(''),
  password: z
    .string({ required_error: 'Password is required' })
    .min(6, 'Password must be at least 6 characters'),
  idToken: z.string().trim().optional(),
  firebaseUid: z.string().trim().optional(),
  cfTurnstileToken: z.string().trim().optional(),
});

export default {
  loginSchema,
  registerSchema,
  refreshSchema,
  logoutSchema,
  firebaseAuthSchema,
  googleAuthSchema,
  forgotPasswordSchema,
  verifyResetOtpSchema,
  resetPasswordSchema,
};
