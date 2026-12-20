/**
 * AppError represents an operational error with an HTTP status code,
 * an error code string, and optional details (e.g., validation issues).
 */
export class AppError extends Error {
  /**
   * @param {string} message - Human-readable error message
   * @param {number} statusCode - HTTP status code (e.g. 400, 401, 403, 404, 409, 500)
   * @param {string} code - Machine-readable error code string (e.g. 'VALIDATION_ERROR', 'UNAUTHORIZED')
   * @param {Array|Object|null} details - Field-level errors or additional context
   */
  constructor(message, statusCode = 500, code = 'INTERNAL_ERROR', details = null) {
    super(message);
    this.name = 'AppError';
    this.statusCode = statusCode;
    this.code = code;
    this.details = details;
    this.isOperational = true;

    Error.captureStackTrace(this, this.constructor);
  }

  static badRequest(message = 'Bad Request', code = 'BAD_REQUEST', details = null) {
    return new AppError(message, 400, code, details);
  }

  static unauthorized(message = 'Unauthorized', code = 'UNAUTHORIZED', details = null) {
    return new AppError(message, 401, code, details);
  }

  static forbidden(message = 'Forbidden', code = 'FORBIDDEN', details = null) {
    return new AppError(message, 403, code, details);
  }

  static notFound(message = 'Resource not found', code = 'NOT_FOUND', details = null) {
    return new AppError(message, 404, code, details);
  }

  static conflict(message = 'Resource conflict', code = 'CONFLICT', details = null) {
    return new AppError(message, 409, code, details);
  }

  static tooManyRequests(message = 'Too many requests. Please try again later.', code = 'RATE_LIMITED', details = null) {
    return new AppError(message, 429, code, details);
  }

  static internal(message = 'An unexpected server error occurred', code = 'INTERNAL_SERVER_ERROR', details = null) {
    return new AppError(message, 500, code, details);
  }
}

export default AppError;
