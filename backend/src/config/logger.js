import pino from 'pino';
import env from './env.js';

/**
 * OptiManager Structured Logger
 * Redacts sensitive credentials, passwords, tokens, and authorization headers.
 */
export const logger = pino({
  level: env.LOG_LEVEL || 'info',
  redact: {
    paths: [
      'req.headers.authorization',
      'req.headers["x-setup-secret"]',
      'password',
      'passwordHash',
      'refreshToken',
      'refreshTokenHash',
      'token',
      'idToken',
      'setupSecret',
      'privateKey',
      'private_key',
      'client_email',
      'serviceAccount',
      '*.password',
      '*.passwordHash',
      '*.token',
      '*.idToken',
      '*.refreshToken',
      '*.privateKey',
      '*.private_key',
      '*.client_email',
      '*.serviceAccount',
    ],
    censor: '[REDACTED]',
  },
  timestamp: pino.stdTimeFunctions.isoTime,
  transport:
    env.NODE_ENV === 'development'
      ? {
          target: 'pino-pretty',
          options: {
            colorize: true,
            translateTime: 'SYS:standard',
            ignore: 'pid,hostname',
          },
        }
      : undefined,
});

export default logger;
