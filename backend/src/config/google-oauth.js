import env from './env.js';
import logger from './logger.js';
import { AppError } from '../utils/app-error.js';

let customGoogleVerifier = null;

/**
 * Allows injecting a mock Google OAuth verifier during automated integration tests.
 * @param {Function|null} verifierFn
 */
export const setMockGoogleVerifier = (verifierFn) => {
  customGoogleVerifier = verifierFn;
};

/**
 * Verify a Google Sign-In credential (idToken, accessToken, or authorization code)
 * directly against Google's OAuth2 endpoints without requiring Firebase.
 *
 * @param {object} params
 * @param {string} [params.idToken]
 * @param {string} [params.accessToken]
 * @param {string} [params.code]
 * @param {string} [params.redirectUri]
 * @returns {Promise<{googleId: string, email: string, emailVerified: boolean, name: string, photoUrl: string}>}
 */
export const verifyGoogleCredentials = async ({
  idToken,
  accessToken,
  code,
  redirectUri,
}) => {
  if (customGoogleVerifier) {
    return customGoogleVerifier({ idToken, accessToken, code, redirectUri });
  }

  let resolvedIdToken = idToken?.trim() || '';
  let resolvedAccessToken = accessToken?.trim() || '';

  // Optional: exchange OAuth2 authorization code for tokens
  if (!resolvedIdToken && !resolvedAccessToken && code) {
    if (!env.GOOGLE_CLIENT_ID || !env.GOOGLE_CLIENT_SECRET) {
      throw AppError.internal(
        'Google OAuth code exchange is not configured on this server (missing GOOGLE_CLIENT_ID or GOOGLE_CLIENT_SECRET).',
        'GOOGLE_OAUTH_NOT_CONFIGURED'
      );
    }

    const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        code: code.trim(),
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        redirect_uri: redirectUri || 'postmessage',
        grant_type: 'authorization_code',
      }),
    });

    const tokenJson = await tokenRes.json().catch(() => ({}));
    if (!tokenRes.ok) {
      logger.warn({ status: tokenRes.status, error: tokenJson.error }, 'Google code exchange failed');
      throw AppError.unauthorized(
        'Failed to exchange Google authorization code. Please sign in again.',
        'INVALID_GOOGLE_TOKEN'
      );
    }

    resolvedIdToken = tokenJson.id_token || '';
    resolvedAccessToken = tokenJson.access_token || '';
  }

  if (resolvedIdToken) {
    const infoUrl = `https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(resolvedIdToken)}`;
    const res = await fetch(infoUrl);
    const payload = await res.json().catch(() => ({}));

    if (!res.ok || !payload.sub) {
      logger.warn({ status: res.status, error: payload.error }, 'Google ID token verification failed');
      throw AppError.unauthorized(
        'Invalid or expired Google Sign-In token. Please try again.',
        'INVALID_GOOGLE_TOKEN'
      );
    }

    if (env.GOOGLE_CLIENT_ID && payload.aud !== env.GOOGLE_CLIENT_ID) {
      logger.warn({ expected: env.GOOGLE_CLIENT_ID, received: payload.aud }, 'Google token audience mismatch');
      throw AppError.unauthorized(
        'Google token audience mismatch. Please contact support.',
        'INVALID_GOOGLE_TOKEN'
      );
    }

    const emailVerified = payload.email_verified === true || payload.email_verified === 'true';
    if (!payload.email || !emailVerified) {
      throw AppError.unauthorized(
        'Your Google account must have a verified email address.',
        'EMAIL_NOT_VERIFIED'
      );
    }

    return {
      googleId: payload.sub,
      email: payload.email.toLowerCase().trim(),
      emailVerified: true,
      name: (payload.name || payload.email.split('@')[0]).trim(),
      photoUrl: payload.picture || '',
    };
  }

  if (resolvedAccessToken) {
    const userInfoRes = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
      headers: { Authorization: `Bearer ${resolvedAccessToken}` },
    });
    const profile = await userInfoRes.json().catch(() => ({}));

    if (!userInfoRes.ok || !profile.sub) {
      logger.warn({ status: userInfoRes.status }, 'Google access token userinfo lookup failed');
      throw AppError.unauthorized(
        'Invalid or expired Google access token. Please sign in again.',
        'INVALID_GOOGLE_TOKEN'
      );
    }

    const emailVerified = profile.email_verified === true || profile.email_verified === 'true';
    if (!profile.email || !emailVerified) {
      throw AppError.unauthorized(
        'Your Google account must have a verified email address.',
        'EMAIL_NOT_VERIFIED'
      );
    }

    return {
      googleId: profile.sub,
      email: profile.email.toLowerCase().trim(),
      emailVerified: true,
      name: (profile.name || profile.email.split('@')[0]).trim(),
      photoUrl: profile.picture || '',
    };
  }

  throw AppError.badRequest(
    'A Google idToken, accessToken, or authorization code is required.',
    'GOOGLE_TOKEN_MISSING'
  );
};
