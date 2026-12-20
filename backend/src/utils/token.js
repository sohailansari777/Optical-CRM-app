import jwt from 'jsonwebtoken';
import crypto from 'node:crypto';
import env from '../config/env.js';

/**
 * OptiManager Token Management Utilities
 * Implements JWT Access Tokens & Cryptographically Hashed Refresh Tokens
 */

/**
 * Generate a short-lived signed JWT Access Token
 * @param {Object} payload
 * @param {string} payload.userId - User ObjectId string
 * @param {string} payload.shopId - Shop ObjectId string
 * @param {string} payload.role - User role ('owner' | 'manager' | 'staff')
 * @returns {string} Signed JWT string
 */
export const generateAccessToken = ({ userId, shopId, role }) => {
  const expiresIn = `${env.ACCESS_TOKEN_MINUTES || 15}m`;
  return jwt.sign(
    {
      sub: String(userId),
      shopId: String(shopId),
      role,
      jti: crypto.randomUUID(),
    },
    env.JWT_ACCESS_SECRET,
    {
      algorithm: 'HS256',
      expiresIn,
      issuer: 'optimanager-api',
      audience: 'optimanager-client',
    }
  );
};

/**
 * Verify a JWT Access Token
 * @param {string} token
 * @returns {Object} Decoded payload
 */
export const verifyAccessToken = (token) => {
  return jwt.verify(token, env.JWT_ACCESS_SECRET, {
    algorithms: ['HS256'],
    issuer: 'optimanager-api',
    audience: 'optimanager-client',
  });
};

/**
 * Generate a cryptographically secure random refresh token string
 * @returns {string} 80-character hex string (40 random bytes)
 */
export const generateRefreshToken = () => {
  return crypto.randomBytes(40).toString('hex');
};

/**
 * Hash a raw refresh token using SHA-256 for secure server-side storage
 * @param {string} rawToken
 * @returns {string} 64-character SHA-256 hex hash
 */
export const hashRefreshToken = (rawToken) => {
  return crypto.createHash('sha256').update(rawToken).digest('hex');
};

export default {
  generateAccessToken,
  verifyAccessToken,
  generateRefreshToken,
  hashRefreshToken,
};
