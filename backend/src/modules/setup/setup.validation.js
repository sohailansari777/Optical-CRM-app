import { z } from 'zod';

export const setupOwnerSchema = z.object({
  setupSecret: z.string().min(1, 'Setup secret is required'),
  shop: z.object({
    name: z.string().trim().min(2, 'Shop name must be at least 2 characters').max(100),
    phone: z.string().trim().min(5, 'Phone number must be at least 5 characters').max(30),
    email: z.string().trim().email('Invalid shop email').optional().or(z.literal('')),
    address: z.string().trim().max(250).optional().default(''),
    currency: z.string().trim().length(3, 'Currency code must be 3 letters (e.g. USD)').default('USD'),
    timezone: z.string().trim().default('UTC'),
  }),
  owner: z.object({
    name: z.string().trim().min(2, 'Owner name must be at least 2 characters').max(100),
    email: z.string().trim().email('Invalid owner email address').toLowerCase(),
    password: z
      .string()
      .min(8, 'Password must be at least 8 characters')
      .max(128, 'Password must not exceed 128 characters')
      .regex(/[A-Z]/, 'Password must contain at least one uppercase letter')
      .regex(/[a-z]/, 'Password must contain at least one lowercase letter')
      .regex(/[0-9]/, 'Password must contain at least one number')
      .optional(),
    firebaseUid: z.string().trim().min(1).optional(),
    mobile: z.string().trim().max(30).optional().default(''),
  }),
});


export default {
  setupOwnerSchema,
};
