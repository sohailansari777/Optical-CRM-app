import { sendError } from '../utils/response.js';

/**
 * OptiManager 404 Not Found Middleware
 * Handles requests directed to unregistered routes.
 */
export const notFoundHandler = (req, res) => {
  return sendError(
    res,
    404,
    'NOT_FOUND',
    `Cannot ${req.method} ${req.originalUrl}`
  );
};

export default notFoundHandler;
