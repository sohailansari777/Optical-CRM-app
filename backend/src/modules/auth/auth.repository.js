import { Session } from '../sessions/session.model.js';
import { User } from '../users/user.model.js';
import { Shop } from '../shops/shop.model.js';

export class AuthRepository {
  async findUserByEmail(email) {
    return User.findOne({ email: email.toLowerCase() });
  }

  async findUserById(userId) {
    return User.findById(userId).select('-passwordHash');
  }

  async findShopById(shopId) {
    return Shop.findById(shopId);
  }

  async createSession(sessionData) {
    return Session.create(sessionData);
  }

  async findSessionByHash(refreshTokenHash) {
    return Session.findOne({ refreshTokenHash });
  }

  async revokeSession(sessionId) {
    return Session.findByIdAndUpdate(
      sessionId,
      { $set: { revokedAt: new Date() } },
      { new: true }
    );
  }

  async revokeAllUserSessions(userId) {
    return Session.updateMany(
      { userId, revokedAt: null },
      { $set: { revokedAt: new Date() } }
    );
  }
}

export const authRepository = new AuthRepository();
export default authRepository;
