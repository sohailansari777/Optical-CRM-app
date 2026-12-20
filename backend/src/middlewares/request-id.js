import crypto from 'node:crypto';

/**
 * OptiManager Request ID Middleware
 * Assigns a unique identifier to every incoming HTTP request for distributed tracing and logging.
 */
export const requestIdMiddleware = (req, res, next) => {
  const existingId = req.headers['x-request-id'];
  const requestId = existingId && typeof existingId === 'string' ? existingId : crypto.randomUUID();

  req.id = requestId;
  res.setHeader('X-Request-Id', requestId);
  next();
};

export default requestIdMiddleware;
