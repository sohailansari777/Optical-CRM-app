import { AppError } from '../utils/app-error.js';

/**
 * OptiManager Role Authorization Middleware Factory
 * Restricts access to specified roles (e.g. 'owner', 'manager', 'staff').
 * 
 * @param {string[]} allowedRoles - List of permitted roles
 */
export const authorize = (allowedRoles = []) => {
  return (req, res, next) => {
    if (!req.user) {
      return next(
        AppError.unauthorized('User must be authenticated before checking permissions.')
      );
    }

    if (!allowedRoles.includes(req.user.role)) {
      return next(
        AppError.forbidden(
          `Access denied. Role '${req.user.role}' lacks permission to perform this action. Required roles: ${allowedRoles.join(', ')}`,
          'INSUFFICIENT_PERMISSIONS'
        )
      );
    }

    next();
  };
};

export default authorize;
