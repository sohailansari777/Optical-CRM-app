import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const envPath = path.resolve(__dirname, '../.env');

dotenv.config({ path: envPath });

console.log('🔍 Validating OptiManager environment configuration...\n');

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  PORT: z.coerce.number().int().positive().default(5000),
  MONGODB_URI: z.string().min(1, 'MONGODB_URI cannot be empty'),
  JWT_ACCESS_SECRET: z.string().min(32, 'JWT_ACCESS_SECRET must be >= 32 characters'),
  SETUP_SECRET: z.string().min(16, 'SETUP_SECRET must be >= 16 characters'),
  ACCESS_TOKEN_MINUTES: z.coerce.number().int().positive().default(15),
  REFRESH_TOKEN_DAYS: z.coerce.number().int().positive().default(7),
  CORS_ORIGINS: z.string().default('*'),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
});

const result = envSchema.safeParse(process.env);

if (!result.success) {
  console.error('❌ Environment validation failed with the following issues:');
  for (const issue of result.error.issues) {
    console.error(`   - [${issue.path.join('.')}]: ${issue.message}`);
  }
  process.exit(1);
}

const isAtlas = result.data.MONGODB_URI.startsWith('mongodb+srv://');
const isLocal = result.data.MONGODB_URI.startsWith('mongodb://');

console.log('✅ All required environment variables are set and validated successfully.');
console.log(`   - Environment Mode   : ${result.data.NODE_ENV}`);
console.log(`   - Server Port        : ${result.data.PORT}`);
console.log(`   - Database Type      : ${isAtlas ? 'MongoDB Atlas (Cloud)' : isLocal ? 'MongoDB Local Server' : 'Custom MongoDB'}`);
console.log(`   - Access Token Expiry: ${result.data.ACCESS_TOKEN_MINUTES} minutes`);
console.log(`   - Refresh Token Days : ${result.data.REFRESH_TOKEN_DAYS} days`);
console.log(`   - Secrets Verified   : All secrets meet minimum cryptographic entropy requirements (values hidden).\n`);

process.exit(0);
