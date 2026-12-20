import AppError from '../utils/app-error.js';
import { sendError } from '../utils/response.js';
import logger from '../config/logger.js';
import env from '../config/env.js';

/**
 * OptiManager Centralized Error Handling Middleware
 * Normalizes all operational, database, and system errors into standard JSON responses.
 */
export const errorHandler = (err, req, res, next) => {
  // If response has already started streaming, delegate to default Express handler
  if (res.headersSent) {
    return next(err);
  }

  // 1. Known Operational AppError
  if (err instanceof AppError) {
    return sendError(res, err.statusCode, err.code, err.message, err.details);
  }

  // 2. Mongoose Validation Error
  if (err.name === 'ValidationError') {
    const details = Object.values(err.errors || {}).map((item) => ({
      field: item.path,
      message: item.message,
    }));
    return sendError(res, 400, 'VALIDATION_ERROR', 'Database validation failed.', details);
  }

  // 3. Mongoose Cast Error (Invalid ObjectId)
  if (err.name === 'CastError') {
    return sendError(
      res,
      400,
      'INVALID_IDENTIFIER',
      `Invalid format for identifier: ${err.path || 'id'}`
    );
  }

  // 4. MongoDB Duplicate Key Error (Code 11000)
  if (err.code === 11000) {
    const keys = Object.keys(err.keyPattern || err.keyValue || {});
    const field = keys.length > 0 ? keys[0] : 'field';
    return sendError(
      res,
      409,
      'DUPLICATE_RESOURCE',
      `A record with this ${field} already exists.`
    );
  }

  // 5. JWT Errors
  if (err.name === 'TokenExpiredError') {
    return sendError(res, 401, 'TOKEN_EXPIRED', 'Access token has expired. Please refresh your session.');
  }

  if (err.name === 'JsonWebTokenError') {
    return sendError(res, 401, 'INVALID_TOKEN', 'Access token is invalid or malformed.');
  }

  // 6. JSON Parse Syntax Error (malformed body)
  if (err instanceof SyntaxError && err.status === 400 && 'body' in err) {
    return sendError(res, 400, 'MALFORMED_JSON', 'Malformed JSON in request body.');
  }

  // 7. Unhandled / Server Errors
  logger.error(
    {
      err: err.message,
      stack: env.NODE_ENV !== 'production' ? err.stack : undefined,
      requestId: req.id,
      url: req.originalUrl,
      method: req.method,
    },
    'Unhandled server error occurred'
  );

  return sendError(
    res,
    500,
    'INTERNAL_SERVER_ERROR',
    env.NODE_ENV === 'production'
      ? 'An unexpected server error occurred. Please contact support.'
      : err.message || 'Internal server error'
  );
};

export default errorHandler;
