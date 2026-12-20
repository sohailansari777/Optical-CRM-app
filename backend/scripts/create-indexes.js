import mongoose from 'mongoose';
import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const envPath = path.resolve(__dirname, '../.env');
dotenv.config({ path: envPath });

import { User } from '../src/modules/users/user.model.js';
import { Shop } from '../src/modules/shops/shop.model.js';
import { Session } from '../src/modules/sessions/session.model.js';
import { InstallationState } from '../src/modules/setup/installation.model.js';

const uri = process.env.MONGODB_URI;

const maskUri = (raw) => {
  if (!raw) return '';
  return raw.replace(/\/\/(.*?)@/, '//*****:*****@');
};

console.log('⚡ Initializing database schema indexes...');
console.log(`Connecting to: ${maskUri(uri)}`);

try {
  await mongoose.connect(uri);

  await Shop.createIndexes();
  console.log(' - Shop collection indexes ensured.');

  await User.createIndexes();
  console.log(' - User collection indexes ensured (unique email, shopId compound).');

  await Session.createIndexes();
  console.log(' - Session collection indexes ensured (TTL expiration, refreshTokenHash).');

  await InstallationState.createIndexes();
  console.log(' - InstallationState collection indexes ensured (singletonKey unique).');

  console.log('✅ All indexes created successfully.\n');
  await mongoose.disconnect();
  process.exit(0);
} catch (err) {
  console.error('❌ Failed creating indexes:', err.message);
  process.exit(1);
}
