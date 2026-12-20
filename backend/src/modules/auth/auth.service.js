import crypto from 'node:crypto';
import mongoose from 'mongoose';
import env from '../../config/env.js';
import { verifyFirebaseIdToken } from '../../config/firebase-admin.js';
import { verifyGoogleCredentials } from '../../config/google-oauth.js';
import { AppError } from '../../utils/app-error.js';
import { sendPasswordResetEmail } from '../../utils/mailer.js';
import { hashPassword, verifyPassword } from '../../utils/password.js';
import {
  generateAccessToken,
  generateRefreshToken,
  hashRefreshToken,
} from '../../utils/token.js';
import { Session } from '../sessions/session.model.js';
import { User } from '../users/user.model.js';
import { Shop } from '../shops/shop.model.js';
import { PasswordReset } from './password-reset.model.js';

const RESET_OTP_TTL_MINUTES = 10;
const MAX_RESET_OTP_ATTEMPTS = 5;

export class AuthService {
  /**
   * Hash an OTP bound to the normalized email address using SHA-256.
   */
  _hashResetOtp(email, otp) {
    return hashRefreshToken(`${email}:${otp}`);
  }

  /**
   * Constant-time hash comparison for OTP verification.
   */
  _isOtpHashMatch(expectedHash, email, otp) {
    const candidateHash = this._hashResetOtp(email, otp);
    const a = Buffer.from(expectedHash, 'hex');
    const b = Buffer.from(candidateHash, 'hex');
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  }

  /**
   * Issue JWT access token, create rotating refresh session, and format auth payload.
   */
  async _issueSessionResponse({ user, shop, userAgent = '', ipAddress = '' }) {
    const accessToken = generateAccessToken({
      userId: user._id,
      shopId: user.shopId,
      role: user.role,
    });

    const rawRefreshToken = generateRefreshToken();
    const refreshTokenHash = hashRefreshToken(rawRefreshToken);
    const refreshDays = env.REFRESH_TOKEN_DAYS || 7;
    const expiresAt = new Date(Date.now() + refreshDays * 24 * 60 * 60 * 1000);

    await Session.create({
      userId: user._id,
      shopId: user.shopId,
      refreshTokenHash,
      userAgent,
      ipAddress,
      expiresAt,
    });

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      expiresIn: (env.ACCESS_TOKEN_MINUTES || 15) * 60,
      user: {
        id: user._id,
        name: user.name,
        email: user.email,
        role: user.role,
        mobile: user.mobile || '',
        photoUrl: user.photoUrl || '',
      },
      shop: {
        id: shop._id,
        name: shop.name,
        currency: shop.currency,
        currencyCode: shop.currencyCode || shop.currency,
        currencySymbol: shop.currencySymbol || '₹',
        countryCode: shop.countryCode || 'IN',
        locale: shop.locale || 'en_IN',
        timezone: shop.timezone,
        phone: shop.phone,
        logoUrl: shop.logoUrl || '',
      },
    };
  }

  /**
   * Shared resolver/auto-provisioner for social logins (Google OAuth & Firebase).
   */
  async _findOrProvisionSocialUser({
    providerField,
    providerId,
    email,
    name,
    photoUrl = '',
    userAgent = '',
    ipAddress = '',
  }) {
    const normalizedEmail = email.toLowerCase().trim();
    const displayName = (name || normalizedEmail.split('@')[0]).trim();

    let user = await User.findOne({ [providerField]: providerId });
    let shop = null;

    if (!user) {
      user = await User.findOne({ email: normalizedEmail });

      if (user) {
        user[providerField] = providerId;
        if (!user.name && displayName) {
          user.name = displayName;
        }
        if (photoUrl && !user.photoUrl) {
          user.photoUrl = photoUrl;
        }
        await user.save();
      }
    }

    if (!user) {
      const existingByProvider = await User.findOne({ [providerField]: providerId });
      if (existingByProvider) {
        user = existingByProvider;
      } else {
        const shopData = {
          name: `${displayName}'s Optical Shop`,
          phone: 'N/A',
          email: normalizedEmail,
          currency: 'INR',
          currencyCode: 'INR',
          currencySymbol: '₹',
          countryCode: 'IN',
          locale: 'en_IN',
          timezone: 'Asia/Kolkata',
        };

        const userData = {
          name: displayName,
          email: normalizedEmail,
          [providerField]: providerId,
          role: 'owner',
          isActive: true,
          photoUrl: photoUrl || '',
          passwordHash: null,
        };

        const createNonTransactional = async () => {
          const newShop = await Shop.create(shopData);
          userData.shopId = newShop._id;
          try {
            user = await User.create(userData);
            shop = newShop;
          } catch (userCreateError) {
            await Shop.findByIdAndDelete(newShop._id);
            if (userCreateError.code === 11000) {
              user =
                (await User.findOne({ [providerField]: providerId })) ||
                (await User.findOne({ email: normalizedEmail }));
              if (!user) {
                throw AppError.conflict(
                  'An account with this identity already exists.',
                  'ACCOUNT_EXISTS'
                );
              }
              shop = await Shop.findById(user.shopId);
            } else {
              throw userCreateError;
            }
          }
        };

        let session = null;
        try {
          session = await mongoose.startSession();
          session.startTransaction();
        } catch (_) {
          session = null;
        }

        if (session) {
          try {
            const [newShop] = await Shop.create([shopData], { session });
            userData.shopId = newShop._id;
            const [newUser] = await User.create([userData], { session });
            await session.commitTransaction();
            user = newUser;
            shop = newShop;
          } catch (txError) {
            try {
              await session.abortTransaction();
            } catch (_) {
              /* already aborted */
            }

            const isTxUnsupported =
              txError.message &&
              (txError.message.includes('Transaction numbers are only allowed') ||
                txError.message.includes('replica set') ||
                txError.code === 20);

            if (isTxUnsupported) {
              await createNonTransactional();
            } else if (txError.code === 11000) {
              user =
                (await User.findOne({ [providerField]: providerId })) ||
                (await User.findOne({ email: normalizedEmail }));
              if (!user) {
                throw AppError.conflict(
                  'An account with this identity already exists.',
                  'ACCOUNT_EXISTS'
                );
              }
              shop = await Shop.findById(user.shopId);
            } else {
              throw txError;
            }
          } finally {
            try {
              await session.endSession();
            } catch (_) {}
          }
        } else {
          await createNonTransactional();
        }
      }
    }

    if (!user.isActive) {
      throw AppError.forbidden(
        'Your account has been deactivated. Please contact the shop owner.',
        'ACCOUNT_DEACTIVATED'
      );
    }

    if (!shop) {
      shop = await Shop.findById(user.shopId);
    }
    if (!shop) {
      throw AppError.notFound('Associated shop not found.', 'SHOP_NOT_FOUND');
    }

    return this._issueSessionResponse({ user, shop, userAgent, ipAddress });
  }

  /**
   * Register a new shop owner account and initialize shop record
   */
  async register({
    fullName,
    shopName,
    email,
    password,
    mobile = '',
    idToken,
    firebaseUid,
    userAgent = '',
    ipAddress = '',
  }) {
    const normalizedEmail = email.toLowerCase().trim();

    const existingUser = await User.findOne({ email: normalizedEmail });
    if (existingUser) {
      throw AppError.conflict(
        'An account with this email address already exists. Please sign in instead.',
        'EMAIL_EXISTS'
      );
    }

    let verifiedUid = firebaseUid;
    if (idToken) {
      try {
        const decoded = await verifyFirebaseIdToken(idToken);
        if (decoded?.uid) {
          verifiedUid = decoded.uid;
        }
      } catch (err) {
        if (err instanceof AppError) throw err;
      }
    }

    if (verifiedUid) {
      const existingByUid = await User.findOne({ firebaseUid: verifiedUid });
      if (existingByUid) {
        throw AppError.conflict(
          'An account linked to this Firebase identity already exists.',
          'ACCOUNT_EXISTS'
        );
      }
    }

    const shop = await Shop.create({
      name: shopName.trim(),
      phone: mobile ? mobile.trim() : 'N/A',
      email: normalizedEmail,
      currency: 'INR',
      currencyCode: 'INR',
      currencySymbol: '₹',
      countryCode: 'IN',
      locale: 'en_IN',
      timezone: 'Asia/Kolkata',
    });

    const passwordHash = await hashPassword(password);

    const userData = {
      name: fullName.trim(),
      email: normalizedEmail,
      mobile: mobile ? mobile.trim() : '',
      passwordHash,
      role: 'owner',
      shopId: shop._id,
      isActive: true,
    };
    if (verifiedUid) {
      userData.firebaseUid = verifiedUid;
    }

    const user = await User.create(userData);
    return this._issueSessionResponse({ user, shop, userAgent, ipAddress });
  }

  /**
   * Authenticate user with email and password
   */
  async login({ email, password, userAgent = '', ipAddress = '' }) {
    const normalizedEmail = email.toLowerCase().trim();

    const user = await User.findOne({ email: normalizedEmail });
    if (!user) {
      throw AppError.unauthorized('Invalid email or password.', 'INVALID_CREDENTIALS');
    }

    const isPasswordValid = await verifyPassword(user.passwordHash, password);
    if (!isPasswordValid) {
      throw AppError.unauthorized('Invalid email or password.', 'INVALID_CREDENTIALS');
    }

    if (!user.isActive) {
      throw AppError.forbidden(
        'Your account has been deactivated. Please contact the shop owner.',
        'ACCOUNT_DEACTIVATED'
      );
    }

    const shop = await Shop.findById(user.shopId);
    if (!shop) {
      throw AppError.notFound('Associated shop not found.', 'SHOP_NOT_FOUND');
    }

    return this._issueSessionResponse({ user, shop, userAgent, ipAddress });
  }

  /**
   * Authenticate user directly via Google OAuth 2.0 (free, no Firebase required)
   */
  async loginWithGoogle({
    idToken,
    accessToken,
    code,
    redirectUri,
    userAgent = '',
    ipAddress = '',
  }) {
    const profile = await verifyGoogleCredentials({
      idToken,
      accessToken,
      code,
      redirectUri,
    });

    if (!profile.googleId) {
      throw AppError.unauthorized('Invalid Google credential: missing subject ID.', 'INVALID_GOOGLE_TOKEN');
    }
    if (!profile.email) {
      throw AppError.unauthorized(
        'Google account must have an associated email address.',
        'EMAIL_REQUIRED'
      );
    }

    return this._findOrProvisionSocialUser({
      providerField: 'googleId',
      providerId: profile.googleId,
      email: profile.email,
      name: profile.name,
      photoUrl: profile.photoUrl,
      userAgent,
      ipAddress,
    });
  }

  /**
   * Authenticate user with Firebase ID token (legacy/optional Google Sign-In)
   */
  async loginWithFirebase({ idToken, userAgent = '', ipAddress = '' }) {
    const decoded = await verifyFirebaseIdToken(idToken);
    const { uid, email, name, photoUrl } = decoded;

    if (!uid) {
      throw AppError.unauthorized('Invalid Firebase token: missing UID.', 'INVALID_FIREBASE_TOKEN');
    }
    if (!email) {
      throw AppError.unauthorized(
        'Google account must have an associated email address.',
        'EMAIL_REQUIRED'
      );
    }

    return this._findOrProvisionSocialUser({
      providerField: 'firebaseUid',
      providerId: uid,
      email,
      name,
      photoUrl,
      userAgent,
      ipAddress,
    });
  }

  /**
   * Initiate Forgot Password flow by generating a 6-digit OTP and emailing it via Gmail SMTP.
   * Always returns a generic success message to prevent email enumeration.
   */
  async requestPasswordReset({ email }) {
    const normalizedEmail = email.toLowerCase().trim();
    const genericResponse = {
      message:
        'If an account with that email exists, a 6-digit password reset code has been sent.',
      expiresInMinutes: RESET_OTP_TTL_MINUTES,
    };

    const user = await User.findOne({ email: normalizedEmail });
    if (!user || !user.isActive) {
      return genericResponse;
    }

    // Invalidate previous unused reset codes for this email
    await PasswordReset.updateMany(
      { email: normalizedEmail, usedAt: null },
      { $set: { usedAt: new Date() } }
    );

    const otp = String(crypto.randomInt(100000, 1000000));
    const otpHash = this._hashResetOtp(normalizedEmail, otp);
    const expiresAt = new Date(Date.now() + RESET_OTP_TTL_MINUTES * 60 * 1000);

    await PasswordReset.create({
      userId: user._id,
      email: normalizedEmail,
      otpHash,
      expiresAt,
    });

    await sendPasswordResetEmail({
      to: normalizedEmail,
      name: user.name,
      otp,
      expiresInMinutes: RESET_OTP_TTL_MINUTES,
    });

    return genericResponse;
  }

  /**
   * Validate an active password reset OTP without consuming it.
   */
  async verifyPasswordResetOtp({ email, otp }) {
    const normalizedEmail = email.toLowerCase().trim();
    const record = await PasswordReset.findOne({
      email: normalizedEmail,
      usedAt: null,
      expiresAt: { $gt: new Date() },
    }).sort({ createdAt: -1 });

    if (!record) {
      throw AppError.badRequest(
        'Invalid or expired verification code. Please request a new one.',
        'INVALID_RESET_OTP'
      );
    }

    if (record.attempts >= MAX_RESET_OTP_ATTEMPTS) {
      record.usedAt = new Date();
      await record.save();
      throw AppError.badRequest(
        'Too many invalid attempts. Please request a new verification code.',
        'RESET_OTP_LOCKED'
      );
    }

    if (!this._isOtpHashMatch(record.otpHash, normalizedEmail, otp.trim())) {
      record.attempts += 1;
      await record.save();
      throw AppError.badRequest(
        'Invalid or expired verification code. Please check the code and try again.',
        'INVALID_RESET_OTP'
      );
    }

    return { valid: true };
  }

  /**
   * Complete password reset using verified OTP and revoke all existing sessions.
   */
  async resetPassword({ email, otp, newPassword }) {
    const normalizedEmail = email.toLowerCase().trim();
    const record = await PasswordReset.findOne({
      email: normalizedEmail,
      usedAt: null,
      expiresAt: { $gt: new Date() },
    }).sort({ createdAt: -1 });

    if (!record) {
      throw AppError.badRequest(
        'Invalid or expired verification code. Please request a new one.',
        'INVALID_RESET_OTP'
      );
    }

    if (record.attempts >= MAX_RESET_OTP_ATTEMPTS) {
      record.usedAt = new Date();
      await record.save();
      throw AppError.badRequest(
        'Too many invalid attempts. Please request a new verification code.',
        'RESET_OTP_LOCKED'
      );
    }

    if (!this._isOtpHashMatch(record.otpHash, normalizedEmail, otp.trim())) {
      record.attempts += 1;
      await record.save();
      throw AppError.badRequest(
        'Invalid or expired verification code. Please check the code and try again.',
        'INVALID_RESET_OTP'
      );
    }

    const user = await User.findById(record.userId);
    if (!user || !user.isActive) {
      throw AppError.badRequest(
        'Unable to reset password for this account.',
        'ACCOUNT_UNAVAILABLE'
      );
    }

    user.passwordHash = await hashPassword(newPassword);
    await user.save();

    record.usedAt = new Date();
    await record.save();

    // Revoke all active refresh sessions so stolen tokens cannot persist after reset
    await Session.updateMany(
      { userId: user._id, revokedAt: null },
      { $set: { revokedAt: new Date() } }
    );

    return {
      message: 'Password has been reset successfully. You can now sign in with your new password.',
    };
  }

  /**
   * Rotate refresh token and issue a fresh access token
   * Detects and protects against token reuse/replay attacks
   */
  async refreshSession({ refreshToken, userAgent = '', ipAddress = '' }) {
    if (!refreshToken) {
      throw AppError.badRequest('Refresh token is required.', 'TOKEN_MISSING');
    }

    const tokenHash = hashRefreshToken(refreshToken);

    const session = await Session.findOne({ refreshTokenHash: tokenHash });
    if (!session) {
      throw AppError.unauthorized('Invalid or expired refresh token.', 'INVALID_REFRESH_TOKEN');
    }

    if (session.revokedAt !== null || session.replacedBySessionId !== null) {
      await Session.updateMany(
        { userId: session.userId, revokedAt: null },
        { $set: { revokedAt: new Date() } }
      );
      throw AppError.unauthorized(
        'Token reuse detected. All active sessions have been terminated for security. Please sign in again.',
        'TOKEN_REUSE_DETECTED'
      );
    }

    if (session.expiresAt <= new Date()) {
      throw AppError.unauthorized(
        'Refresh token has expired. Please sign in again.',
        'REFRESH_TOKEN_EXPIRED'
      );
    }

    const user = await User.findById(session.userId);
    if (!user || !user.isActive) {
      throw AppError.forbidden('User account is invalid or deactivated.', 'ACCOUNT_DEACTIVATED');
    }

    const newAccessToken = generateAccessToken({
      userId: user._id,
      shopId: user.shopId,
      role: user.role,
    });

    const newRawRefreshToken = generateRefreshToken();
    const newRefreshTokenHash = hashRefreshToken(newRawRefreshToken);
    const refreshDays = env.REFRESH_TOKEN_DAYS || 7;
    const expiresAt = new Date(Date.now() + refreshDays * 24 * 60 * 60 * 1000);

    const newSession = await Session.create({
      userId: user._id,
      shopId: user.shopId,
      refreshTokenHash: newRefreshTokenHash,
      userAgent,
      ipAddress,
      expiresAt,
    });

    session.revokedAt = new Date();
    session.replacedBySessionId = newSession._id;
    await session.save();

    return {
      accessToken: newAccessToken,
      refreshToken: newRawRefreshToken,
      expiresIn: (env.ACCESS_TOKEN_MINUTES || 15) * 60,
    };
  }

  /**
   * Revoke a single session on user logout
   */
  async logout({ refreshToken }) {
    if (refreshToken) {
      const tokenHash = hashRefreshToken(refreshToken);
      await Session.findOneAndUpdate(
        { refreshTokenHash: tokenHash, revokedAt: null },
        { $set: { revokedAt: new Date() } }
      );
    }
    return { message: 'Logged out successfully.' };
  }

  /**
   * Revoke all active sessions for the authenticated user
   */
  async logoutAll(userId) {
    await Session.updateMany(
      { userId, revokedAt: null },
      { $set: { revokedAt: new Date() } }
    );
    return { message: 'All active sessions have been revoked.' };
  }

  /**
   * Get current authenticated user profile and shop details
   */
  async getCurrentUser(userId) {
    const user = await User.findById(userId).select('-passwordHash');
    if (!user) {
      throw AppError.notFound('User not found.', 'USER_NOT_FOUND');
    }

    const shop = await Shop.findById(user.shopId);
    return {
      user: {
        id: user._id,
        name: user.name,
        email: user.email,
        role: user.role,
        mobile: user.mobile || '',
        photoUrl: user.photoUrl || '',
        createdAt: user.createdAt,
      },
      shop: shop
        ? {
            id: shop._id,
            name: shop.name,
            phone: shop.phone,
            email: shop.email,
            address: shop.address,
            logoUrl: shop.logoUrl || '',
            currency: shop.currency,
            currencyCode: shop.currencyCode || shop.currency,
            currencySymbol: shop.currencySymbol || '₹',
            countryCode: shop.countryCode || 'IN',
            locale: shop.locale || 'en_IN',
            timezone: shop.timezone,
            settings: shop.settings,
          }
        : null,
    };
  }
}

export const authService = new AuthService();
export default authService;
