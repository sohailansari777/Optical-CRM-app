import { User } from './user.model.js';

export class UserRepository {
  async findById(userId) {
    return User.findById(userId).select('-passwordHash');
  }

  async findByIdWithPassword(userId) {
    return User.findById(userId);
  }

  async findByEmail(email) {
    return User.findOne({ email: email.toLowerCase() });
  }

  async findByShopId(shopId) {
    return User.find({ shopId }).select('-passwordHash').sort({ createdAt: -1 });
  }

  async create(userData) {
    return User.create(userData);
  }

  async updateById(userId, updateData) {
    return User.findByIdAndUpdate(userId, { $set: updateData }, { new: true }).select('-passwordHash');
  }
}

export const userRepository = new UserRepository();
export default userRepository;
