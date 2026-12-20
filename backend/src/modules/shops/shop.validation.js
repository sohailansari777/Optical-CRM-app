import { z } from 'zod';

export const updateShopSchema = z.object({
  name: z.string().trim().min(2).max(100).optional(),
  phone: z.string().trim().min(5).max(30).optional(),
  email: z.string().trim().email().optional().or(z.literal('')),
  address: z.string().trim().max(250).optional(),
  logoUrl: z.string().trim().max(2000000).optional().or(z.literal('')),
  currency: z.string().trim().length(3).optional(),
  currencyCode: z.string().trim().length(3).optional(),
  currencySymbol: z.string().trim().max(5).optional(),
  countryCode: z.string().trim().length(2).optional(),
  locale: z.string().trim().max(10).optional(),
  timezone: z.string().trim().optional(),
  settings: z
    .object({
      taxPercentage: z.number().min(0).max(100).optional(),
      invoicePrefix: z.string().trim().max(10).optional(),
      receiptFooterNote: z.string().trim().max(200).optional(),
      enableWhatsAppAlerts: z.boolean().optional(),
    })
    .optional(),
});

export default {
  updateShopSchema,
};
