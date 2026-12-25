import env from '../config/env.js';
import logger from '../config/logger.js';
import { AppError } from '../utils/app-error.js';
import { asyncHandler } from '../utils/async-handler.js';

let customTurnstileVerifier = null;

/**
 * Allows injecting a mock Turnstile verifier during automated tests.
 * @param {Function|null} verifierFn
 */
export const setMockTurnstileVerifier = (verifierFn) => {
  customTurnstileVerifier = verifierFn;
};

/**
 * Verifies a Cloudflare Turnstile token against Cloudflare's siteverify API.
 */
export const verifyTurnstileToken = async (token, remoteIp = '') => {
  if (customTurnstileVerifier) {
    return customTurnstileVerifier(token, remoteIp);
  }

  const secretKey = env.TURNSTILE_SECRET_KEY?.trim();
  if (!secretKey) {
    return { success: true, skipped: true };
  }

  if (!token || typeof token !== 'string' || !token.trim()) {
    throw AppError.badRequest(
      'Security verification (Cloudflare Turnstile) is required.',
      'TURNSTILE_TOKEN_MISSING'
    );
  }

  const verifyUrl = env.TURNSTILE_VERIFY_URL || 'https://challenges.cloudflare.com/turnstile/v0/siteverify';
  const formBody = new URLSearchParams({
    secret: secretKey,
    response: token.trim(),
  });
  if (remoteIp) {
    formBody.append('remoteip', remoteIp);
  }

  let res;
  try {
    res = await fetch(verifyUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: formBody,
      signal: AbortSignal.timeout(8000),
    });
  } catch (err) {
    logger.error({ err: err.message }, 'Cloudflare Turnstile verification timed out or failed');
    throw new AppError(
      'Security verification timed out. Please try again.',
      504,
      'TURNSTILE_TIMEOUT'
    );
  }

  const outcome = await res.json().catch(() => ({ success: false }));
  if (!res.ok || !outcome.success) {
    logger.warn(
      { errorCodes: outcome['error-codes'] || [] },
      'Cloudflare Turnstile verification failed'
    );
    throw AppError.forbidden(
      'Human verification failed. Please complete the Cloudflare Turnstile check and try again.',
      'TURNSTILE_FAILED'
    );
  }

  return outcome;
};

/**
 * Express middleware protecting public auth endpoints with Cloudflare Turnstile.
 * - Automatically bypassed if TURNSTILE_SECRET_KEY is not configured.
 * - Automatically accepts pre-verified requests from the Cloudflare Auth Worker
 *   when CLOUDFLARE_WORKER_SHARED_SECRET matches `x-cloudflare-worker-secret`.
 */
export const verifyTurnstile = asyncHandler(async (req, res, next) => {
  const workerSecret = env.CLOUDFLARE_WORKER_SHARED_SECRET?.trim();
  const incomingWorkerSecret = req.headers['x-cloudflare-worker-secret'];

  if (workerSecret && incomingWorkerSecret && incomingWorkerSecret === workerSecret) {
    return next();
  }

  const secretKey = env.TURNSTILE_SECRET_KEY?.trim();
  if (!secretKey && !customTurnstileVerifier) {
    return next();
  }

  // In test mode, only enforce Turnstile when a mock verifier is explicitly set
  // or when the request passes x-enforce-turnstile header.
  if (env.NODE_ENV === 'test' && !customTurnstileVerifier && !req.headers['x-enforce-turnstile']) {
    return next();
  }

  const token =
    req.body?.cfTurnstileToken ||
    req.body?.turnstileToken ||
    req.headers['cf-turnstile-response'];

  const remoteIp = req.headers['cf-connecting-ip'] || req.ip || '';
  await verifyTurnstileToken(token, remoteIp);

  return next();
});

export default verifyTurnstile;
