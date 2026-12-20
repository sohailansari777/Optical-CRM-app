import argon2 from 'argon2';

/**
 * OptiManager Password Security Utilities
 * Uses Argon2id - the winner of the Password Hashing Competition (PHC).
 * Resistant to GPU-cracking and side-channel attacks.
 */

const ARGON2_OPTIONS = {
  type: argon2.argon2id,
  memoryCost: 65536, // 64 MB
  timeCost: 3,       // 3 iterations
  parallelism: 4,    // 4 threads
};

/**
 * Hash a plaintext password using Argon2id
 * @param {string} password
 * @returns {Promise<string>} Encoded Argon2id hash string
 */
export const hashPassword = async (password) => {
  if (!password || typeof password !== 'string') {
    throw new Error('Password must be a non-empty string');
  }
  return argon2.hash(password, ARGON2_OPTIONS);
};

/**
 * Verify a plaintext password against an Argon2id hash
 * @param {string} hash
 * @param {string} password
 * @returns {Promise<boolean>}
 */
export const verifyPassword = async (hash, password) => {
  if (!hash || !password) {
    return false;
  }
  try {
    return await argon2.verify(hash, password);
  } catch {
    return false;
  }
};

export default {
  hashPassword,
  verifyPassword,
};
