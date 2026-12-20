import crypto from 'node:crypto';
import env from '../config/env.js';

const ALGORITHM = 'aes-256-gcm';

function _getEncryptionKey() {
  const secret = env.JWT_ACCESS_SECRET || 'optimanager-fallback-dev-secret-key-32chars';
  return crypto.createHash('sha256').update(`optimanager-ai-key-v1:${secret}`).digest();
}

/**
 * Encrypts a sensitive API key string using AES-256-GCM before storing in MongoDB.
 * Format: ivHex:authTagHex:cipherHex
 * @param {string} plainText
 * @returns {string}
 */
export const encryptSecret = (plainText) => {
  const value = String(plainText || '').trim();
  if (!value) return '';
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv(ALGORITHM, _getEncryptionKey(), iv);
  const encrypted = Buffer.concat([cipher.update(value, 'utf8'), cipher.final()]);
  const authTag = cipher.getAuthTag();
  return `${iv.toString('hex')}:${authTag.toString('hex')}:${encrypted.toString('hex')}`;
};

/**
 * Decrypts an AES-256-GCM payload produced by encryptSecret.
 * Returns empty string if input is empty or invalid.
 * @param {string} payload
 * @returns {string}
 */
export const decryptSecret = (payload) => {
  const raw = String(payload || '').trim();
  if (!raw) return '';
  const parts = raw.split(':');
  if (parts.length !== 3) return '';
  try {
    const [ivHex, tagHex, dataHex] = parts;
    const decipher = crypto.createDecipheriv(
      ALGORITHM,
      _getEncryptionKey(),
      Buffer.from(ivHex, 'hex')
    );
    decipher.setAuthTag(Buffer.from(tagHex, 'hex'));
    const decrypted = Buffer.concat([
      decipher.update(Buffer.from(dataHex, 'hex')),
      decipher.final(),
    ]);
    return decrypted.toString('utf8');
  } catch (_) {
    return '';
  }
};

/**
 * Masks an API key for safe display in UI (never exposes the full secret).
 * @param {string} apiKey
 * @returns {string}
 */
export const maskApiKey = (apiKey) => {
  const value = String(apiKey || '').trim();
  if (!value) return '';
  if (value.length <= 8) return '****';
  return `${value.slice(0, 4)}...${value.slice(-4)}`;
};

export default {
  encryptSecret,
  decryptSecret,
  maskApiKey,
};
