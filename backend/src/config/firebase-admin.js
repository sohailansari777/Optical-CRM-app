import admin from 'firebase-admin';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import logger from './logger.js';
import { AppError } from '../utils/app-error.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

let firebaseApp = null;
let customTokenVerifier = null;

/**
 * Safely resolves the Firebase service account JSON path.
 * Checks GOOGLE_APPLICATION_CREDENTIALS, FIREBASE_SERVICE_ACCOUNT_PATH,
 * and the default ./secrets/firebase-service-account.json.
 *
 * @returns {string|null} Resolved absolute file path or null if not found
 */
const resolveServiceAccountPath = () => {
  const candidatePaths = [];

  if (process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    candidatePaths.push(process.env.GOOGLE_APPLICATION_CREDENTIALS);
  }
  if (process.env.FIREBASE_SERVICE_ACCOUNT_PATH) {
    candidatePaths.push(process.env.FIREBASE_SERVICE_ACCOUNT_PATH);
  }

  // Standard backend secret locations
  candidatePaths.push(path.resolve(process.cwd(), 'secrets', 'firebase-service-account.json'));
  candidatePaths.push(path.resolve(__dirname, '../../secrets/firebase-service-account.json'));

  for (const candidate of candidatePaths) {
    if (!candidate) continue;
    const resolved = path.isAbsolute(candidate)
      ? candidate
      : path.resolve(process.cwd(), candidate);

    if (fs.existsSync(resolved)) {
      try {
        const stats = fs.statSync(resolved);
        if (stats.isFile()) {
          return resolved;
        }
      } catch (_) {
        // Skip unreadable files safely
      }
    }
  }

  return null;
};

/**
 * Initialize Firebase Admin SDK as a singleton.
 * Safe for local development reloads and production workloads.
 *
 * Requirements:
 * - Initialize Firebase Admin SDK exactly once.
 * - Never log private keys or raw service account JSON.
 * - Validate Firebase project ID.
 * - Support Google Application Default Credentials in production environments.
 * - Graceful fallback with clear diagnostic messages.
 */
export const initializeFirebaseAdmin = () => {
  if (firebaseApp) {
    return firebaseApp;
  }

  // Avoid creating multiple Firebase Admin app instances during development reloads
  if (admin.apps && admin.apps.length > 0) {
    firebaseApp = admin.apps[0];
    return firebaseApp;
  }

  try {
    const configuredProjectId = process.env.FIREBASE_PROJECT_ID?.trim();
    let credential = null;
    let resolvedProjectId = configuredProjectId || null;

    // 1. Check for service account JSON file on the server
    const serviceAccountFilePath = resolveServiceAccountPath();

    if (serviceAccountFilePath) {
      try {
        const fileContent = fs.readFileSync(serviceAccountFilePath, 'utf8');
        const serviceAccount = JSON.parse(fileContent);

        if (serviceAccount.project_id) {
          if (configuredProjectId && configuredProjectId !== serviceAccount.project_id) {
            logger.warn(
              {
                configuredProjectId,
                serviceAccountProjectId: serviceAccount.project_id,
              },
              'Configured FIREBASE_PROJECT_ID differs from service account file project_id. Using service account project_id.'
            );
          }
          resolvedProjectId = serviceAccount.project_id;
        }

        credential = admin.credential.cert(serviceAccount);
        logger.info(
          { projectId: resolvedProjectId },
          'Firebase Admin SDK initialized using local service account credentials.'
        );
      } catch (parseError) {
        logger.error(
          { error: parseError.message },
          'Failed to parse Firebase service account JSON file. Please verify file integrity.'
        );
      }
    }

    // 2. Inline service account JSON (for cloud container deployments)
    if (!credential && process.env.FIREBASE_SERVICE_ACCOUNT_KEY) {
      try {
        let jsonString = process.env.FIREBASE_SERVICE_ACCOUNT_KEY.trim();
        if (!jsonString.startsWith('{')) {
          try {
            jsonString = Buffer.from(jsonString, 'base64').toString('utf8');
          } catch (_) {
            // keep raw string if not base64
          }
        }
        const serviceAccount = JSON.parse(jsonString);
        if (serviceAccount.project_id) {
          resolvedProjectId = serviceAccount.project_id;
        }
        credential = admin.credential.cert(serviceAccount);
        logger.info(
          { projectId: resolvedProjectId },
          'Firebase Admin SDK initialized using inline service account credentials.'
        );
      } catch (inlineErr) {
        logger.error('Failed to parse FIREBASE_SERVICE_ACCOUNT_KEY environment variable.');
      }
    }

    // 3. Application Default Credentials (for GCP / Cloud Run / GKE workload identity)
    if (!credential) {
      if (process.env.GOOGLE_APPLICATION_CREDENTIALS || process.env.NODE_ENV === 'production') {
        try {
          credential = admin.credential.applicationDefault();
          logger.info(
            { projectId: resolvedProjectId },
            'Firebase Admin SDK initialized using Application Default Credentials.'
          );
        } catch (adcError) {
          logger.warn(
            { error: adcError.message },
            'Application Default Credentials not available in this environment.'
          );
        }
      }
    }

    // 4. Initialize app if credential or project ID is available
    if (credential || resolvedProjectId) {
      firebaseApp = admin.initializeApp({
        credential: credential || undefined,
        projectId: resolvedProjectId || undefined,
      });
      return firebaseApp;
    }

    logger.warn(
      'Firebase Admin SDK not initialized: No valid service account JSON or Application Default Credentials found. Token verification will require configuration.'
    );
    return null;
  } catch (error) {
    logger.error({ err: error.message }, 'Failed to initialize Firebase Admin SDK.');
    return null;
  }
};

/**
 * Return the current initialized Firebase Admin app or null.
 */
export const getFirebaseAdminApp = () => {
  return firebaseApp || initializeFirebaseAdmin();
};

/**
 * Verify a Firebase Authentication ID token.
 * Validates cryptographic signature, issuer, audience, and revocation status.
 *
 * In automated test suites, supports registered mock verifier via `setMockTokenVerifier`.
 *
 * @param {string} idToken - Raw Firebase ID token from client
 * @param {boolean} checkRevoked - Whether to verify if the token has been revoked (default: true)
 * @returns {Promise<{ uid: string, email: string, emailVerified: boolean, name?: string }>}
 */
export const verifyFirebaseIdToken = async (idToken, checkRevoked = true) => {
  if (!idToken || typeof idToken !== 'string' || idToken.trim().length === 0) {
    throw AppError.unauthorized('Firebase ID token is required.', 'TOKEN_MISSING');
  }

  try {
    // Support deterministic test mocks without network dependencies
    if (customTokenVerifier) {
      return await customTokenVerifier(idToken);
    }

    const app = getFirebaseAdminApp();
    if (!app) {
      throw AppError.internal(
        'Firebase Authentication service is not configured on this server. Please contact administrator.',
        'FIREBASE_UNCONFIGURED'
      );
    }

    const decodedToken = await admin.auth(app).verifyIdToken(idToken.trim(), checkRevoked);
    return {
      uid: decodedToken.uid,
      email: decodedToken.email ? decodedToken.email.toLowerCase() : '',
      emailVerified: Boolean(decodedToken.email_verified),
      name: decodedToken.name || '',
      photoUrl: decodedToken.picture || '',
    };
  } catch (error) {
    if (error instanceof AppError) {
      throw error;
    }

    logger.warn({ code: error.code }, 'Firebase ID token verification failed.');

    if (error.code === 'auth/id-token-expired') {
      throw AppError.unauthorized(
        'Firebase token has expired. Please sign in with Google again.',
        'FIREBASE_TOKEN_EXPIRED'
      );
    }
    if (error.code === 'auth/id-token-revoked') {
      throw AppError.unauthorized(
        'Firebase token has been revoked. Please sign in again.',
        'FIREBASE_TOKEN_REVOKED'
      );
    }
    if (error.code === 'auth/argument-error' || error.code === 'auth/invalid-id-token') {
      throw AppError.unauthorized('Invalid Firebase ID token format or signature.', 'INVALID_FIREBASE_TOKEN');
    }

    throw AppError.unauthorized('Invalid Firebase ID token.', 'INVALID_FIREBASE_TOKEN');
  }
};

/**
 * Set a mock token verifier for testing.
 * @param {Function|null} verifierFn
 */
export const setMockTokenVerifier = (verifierFn) => {
  customTokenVerifier = verifierFn;
};

export default {
  initializeFirebaseAdmin,
  getFirebaseAdminApp,
  verifyFirebaseIdToken,
  setMockTokenVerifier,
  admin,
};
