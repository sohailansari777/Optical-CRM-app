/**
 * OptiManager Standard API Response Helpers
 * Ensures consistent JSON responses across all endpoints.
 */

/**
 * Send standard success response
 * @param {import('express').Response} res
 * @param {number} statusCode
 * @param {*} data
 * @param {string|null} message
 */
export const sendSuccess = (res, statusCode = 200, data = {}, message = null) => {
  const payload = {
    success: true,
    data: data || {},
  };

  if (message && typeof payload.data === 'object' && !Array.isArray(payload.data) && !payload.data.message) {
    payload.data.message = message;
  }

  return res.status(statusCode).json(payload);
};

/**
 * Send standard error response
 * @param {import('express').Response} res
 * @param {number} statusCode
 * @param {string} code
 * @param {string} message
 * @param {Array|Object|null} details
 */
export const sendError = (res, statusCode = 500, code = 'INTERNAL_ERROR', message = 'An error occurred', details = null) => {
  const payload = {
    success: false,
    error: {
      code,
      message,
      ...(details !== null && { details }),
    },
  };

  return res.status(statusCode).json(payload);
};

export default {
  sendSuccess,
  sendError,
};
