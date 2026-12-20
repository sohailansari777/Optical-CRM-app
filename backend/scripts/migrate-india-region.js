import mongoose from 'mongoose';
import dotenv from 'dotenv';
dotenv.config();

async function run() {
  if (!process.env.MONGODB_URI) {
    console.error('Missing MONGODB_URI');
    process.exit(1);
  }

  await mongoose.connect(process.env.MONGODB_URI);
  console.log('Connected to MongoDB Atlas');

  const result = await mongoose.connection.db.collection('shops').updateMany(
    {},
    {
      $set: {
        currency: 'INR',
        currencyCode: 'INR',
        currencySymbol: '₹',
        countryCode: 'IN',
        locale: 'en_IN',
        timezone: 'Asia/Kolkata',
      },
    }
  );

  console.log(`Updated ${result.modifiedCount} shop(s) to India regional settings (INR, ₹, en_IN, Asia/Kolkata, IN).`);
  const shops = await mongoose.connection.db.collection('shops').find().toArray();
  for (const s of shops) {
    console.log(`- Shop "${s.name}": currency=${s.currency}, symbol=${s.currencySymbol}, locale=${s.locale}, timezone=${s.timezone}, country=${s.countryCode}`);
  }

  await mongoose.disconnect();
  console.log('Migration complete.');
}

run().catch((err) => {
  console.error('Migration failed:', err);
  process.exit(1);
});
