import mongoose from 'mongoose';
import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
dotenv.config({ path: path.resolve(__dirname, '../.env') });

const uri = process.env.MONGODB_URI;

export async function migrateCustomerIndexes() {
  console.log('🔄 Checking & migrating customer collection indexes...');
  const coll = mongoose.connection.db.collection('customers');
  const idxs = await coll.indexes();

  for (const idx of idxs) {
    // Drop outdated shopId_1_phone_1 if missing partialFilterExpression
    if (idx.name === 'shopId_1_phone_1') {
      const hasProperFilter = idx.partialFilterExpression &&
        idx.partialFilterExpression.phone &&
        idx.partialFilterExpression.phone.$gt === '';
      if (!hasProperFilter) {
        console.log(' -> Dropping outdated non-partial unique index shopId_1_phone_1...');
        await coll.dropIndex('shopId_1_phone_1');
      }
    }

    // Drop any unique index on customer name or username
    if (idx.unique && (idx.name.includes('name') || idx.name.includes('username') || (idx.key && (idx.key.name || idx.key.username)))) {
      console.log(` -> Dropping incorrect unique name/username index: ${idx.name}`);
      await coll.dropIndex(idx.name);
    }
  }

  // Ensure unique index with partialFilterExpression on phone > ''
  console.log(' -> Ensuring partial unique index on { shopId: 1, phone: 1 } (phone > "")...');
  await coll.createIndex(
    { shopId: 1, phone: 1 },
    {
      unique: true,
      partialFilterExpression: { phone: { $gt: '' } },
      background: true,
    }
  );

  // Ensure non-unique compound search indexes
  await coll.createIndex({ shopId: 1, name: 1 }, { background: true });
  await coll.createIndex({ shopId: 1, createdAt: -1 }, { background: true });

  const finalIdxs = await coll.indexes();
  console.log('✅ Final customer indexes:');
  console.log(JSON.stringify(finalIdxs, null, 2));
}

// Standalone execution
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    await mongoose.connect(uri);
    await migrateCustomerIndexes();
    await mongoose.disconnect();
    console.log('🎉 Customer indexes migrated successfully.');
    process.exit(0);
  } catch (err) {
    console.error('❌ Migration failed:', err);
    process.exit(1);
  }
}
