import dotenv from 'dotenv';
import { z } from 'zod';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Load .env file relative to backend root
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const envPath = path.resolve(__dirname, '../../.env');
dotenv.config({ path: envPath });

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  PORT: z.coerce.number().int().positive().default(5000),
  MONGODB_URI: z.string().min(1, 'MONGODB_URI is required and cannot be empty'),
  JWT_ACCESS_SECRET: z.string().min(32, 'JWT_ACCESS_SECRET must be at least 32 characters long'),
  SETUP_SECRET: z.string().min(16, 'SETUP_SECRET must be at least 16 characters long'),
  ACCESS_TOKEN_MINUTES: z.coerce.number().int().positive().default(15),
  REFRESH_TOKEN_DAYS: z.coerce.number().int().positive().default(30),
  CORS_ORIGINS: z.string().default('*'),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
  FIREBASE_PROJECT_ID: z.string().optional(),
  GOOGLE_APPLICATION_CREDENTIALS: z.string().optional(),
  // Direct Free Google OAuth 2.0 (without Firebase)
  GOOGLE_CLIENT_ID: z.string().optional(),
  GOOGLE_CLIENT_SECRET: z.string().optional(),
  // Cloudflare Turnstile (Free Anti-Bot Protection)
  TURNSTILE_SECRET_KEY: z.string().optional(),
  TURNSTILE_VERIFY_URL: z.string().optional(),
  CLOUDFLARE_WORKER_SHARED_SECRET: z.string().optional(),
  // Brevo HTTP Email API (Free 300 emails/day, no custom domain needed, works on Render)
  BREVO_API_KEY: z.string().optional(),
  BREVO_FROM: z.string().optional(),
  // Resend HTTP Email API (Recommended with custom verified domain)
  RESEND_API_KEY: z.string().optional(),
  RESEND_FROM: z.string().optional(),
  // Free Gmail SMTP for OTP Emails (Optional alternative to Resend)
  SMTP_HOST: z.string().optional(),
  SMTP_PORT: z.coerce.number().int().positive().optional(),
  SMTP_USER: z.string().optional(),
  SMTP_APP_PASSWORD: z.string().optional(),
  SMTP_FROM: z.string().optional(),
  // Optional Google Gemini Free-Tier AI Assistant (Fallback when shop sets no custom key)
  GEMINI_API_KEY: z.string().optional(),
  GEMINI_MODEL: z.string().optional(),
});

const parsed = envSchema.safeParse(process.env);

if (!parsed.success) {
  const formattedErrors = parsed.error.issues
    .map((issue) => ` - [${issue.path.join('.')}]: ${issue.message}`)
    .join('\n');
  console.error('\n❌ FATAL: Environment configuration validation failed:');
  console.error(formattedErrors);
  console.error('\nPlease verify your .env file matches .env.example requirements.\n');
  if (process.env.NODE_ENV !== 'test') {
    process.exit(1);
  }
}

export const env = parsed.success ? parsed.data : process.env;
export default env;
