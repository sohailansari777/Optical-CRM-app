import { z } from 'zod';

export const ALLOWED_GEMINI_MODELS = [
  'gemini-3.5-flash-lite',
  'gemini-3.5-flash',
  'gemini-3.0-flash',
  'gemini-2.5-flash-lite',
];

export const updateAiConfigSchema = z.object({
  apiKey: z.string().trim().min(10, 'Enter a valid Gemini API key').max(256).optional(),
  model: z.enum(ALLOWED_GEMINI_MODELS).optional(),
});

export const aiChatSchema = z.object({
  message: z
    .string()
    .trim()
    .min(1, 'Please enter a message.')
    .max(1000, 'Message cannot exceed 1000 characters.'),
  history: z
    .array(
      z.object({
        role: z.enum(['user', 'assistant']),
        content: z.string().trim().max(1000),
      })
    )
    .max(10)
    .optional()
    .default([]),
});

export default {
  ALLOWED_GEMINI_MODELS,
  updateAiConfigSchema,
  aiChatSchema,
};
