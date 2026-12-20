import { connectDatabase, disconnectDatabase } from '../src/config/database.js';
import { User } from '../src/modules/users/user.model.js';
import { hashPassword } from '../src/utils/password.js';

async function main() {
  await connectDatabase();
  const hash = await hashPassword('Password123!');
  await User.updateOne({ email: 'pos.test@sharmaeyecare.com' }, { $set: { passwordHash: hash } });
  const sohailHash = await hashPassword('Sohail07#');
  await User.updateOne({ email: 'sohail7277559@gmail.com' }, { $set: { passwordHash: sohailHash } });
  console.log('Successfully set password Sohail07# for sohail7277559@gmail.com');
  await disconnectDatabase();
}

main().catch(console.error);
