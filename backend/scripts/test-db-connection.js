import mongoose from 'mongoose';
import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const envPath = path.resolve(__dirname, '../.env');
dotenv.config({ path: envPath });

const uri = process.env.MONGODB_URI;

const sanitizeUri = (raw) => {
  if (!raw) return '<EMPTY>';
  return raw.replace(/\/\/(.*?)@/, '//*****:*****@');
};

console.log('📡 Testing MongoDB Database Connection...');
console.log(`Target: ${sanitizeUri(uri)}\n`);

if (!uri || uri.includes('YOUR_USERNAME') || uri.includes('YOUR_NEW_PASSWORD')) {
  console.log('⚠️  Notice: MongoDB URI currently contains placeholder credentials.');
  console.log('    To connect to MongoDB Atlas, please update backend/.env with your real Atlas username and password.');
  console.log('    Or use local MongoDB: mongodb://127.0.0.1:27017/opt_manager_dev\n');
  process.exit(1);
}

try {
  await mongoose.connect(uri, {
    serverSelectionTimeoutMS: 5000,
    connectTimeoutMS: 7000,
  });

  const state = mongoose.connection.readyState;
  if (state === 1) {
    console.log('✅ Connection Successful!');
    console.log(`   - Database Name : ${mongoose.connection.name}`);
    console.log(`   - Host Cluster  : ${mongoose.connection.host}`);
    console.log('   - Connection State: 1 (Connected & Ready)\n');
  }

  await mongoose.disconnect();
  console.log('Disconnected gracefully.');
  process.exit(0);
} catch (error) {
  console.error('\n❌ MongoDB Connection Failed:');
  console.error(`   Error Name: ${error.name}`);
  console.error(`   Details   : ${error.message}\n`);

  if (error.message.includes('bad auth') || error.message.includes('Authentication failed')) {
    console.error('👉 Suggested Fix: Double-check your database username and password in backend/.env.');
    console.error('   Ensure special characters in the password are properly URL-encoded if needed.');
  } else if (error.message.includes('querySrv ETIMEOUT') || error.message.includes('ENOTFOUND') || error.message.includes('ETIMEDOUT')) {
    console.error('👉 Suggested Fix: Check your network/DNS connectivity or Atlas Network Access list.');
    console.error('   In MongoDB Atlas -> Network Access, ensure your current IP address (or 0.0.0.0/0) is allowed.');
  } else if (error.message.includes('ECONNREFUSED')) {
    console.error('👉 Suggested Fix: Local MongoDB service is not accepting connections on that port.');
  }

  process.exit(1);
}
