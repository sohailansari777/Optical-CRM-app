/**
 * Catches asynchronous errors in Express route handlers and forwards them to next().
 * Eliminates repetitive try-catch blocks across controllers.
 * 
 * @param {Function} fn - Async express handler function (req, res, next)
 * @returns {Function} Express middleware handler
 */
export const asyncHandler = (fn) => {
  return (req, res, next) => {
    Promise.resolve(fn(req, res, next)).catch(next);
  };
};

export default asyncHandler;
