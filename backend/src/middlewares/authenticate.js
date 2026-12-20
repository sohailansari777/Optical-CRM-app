import { verifyAccessToken } from '../utils/token.js';
import { AppError } from '../utils/app-error.js';
import { asyncHandler } from '../utils/async-handler.js';
import { User } from '../modules/users/user.model.js';

/**
 * OptiManager Authentication Middleware
 * Validates the JWT Bearer token and verifies user active status from the database.
 */
export const authenticate = asyncHandler(async (req, res, next) => {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw AppError.unauthorized(
      'Authentication token is missing. Please provide a valid Bearer token.',
      'TOKEN_MISSING'
    );
  }

  const token = authHeader.split(' ')[1];
  if (!token) {
    throw AppError.unauthorized('Bearer token malformed.', 'TOKEN_MALFORMED');
  }

  let decoded;
  try {
    decoded = verifyAccessToken(token);
  } catch (err) {
    if (err.name === 'TokenExpiredError') {
      throw AppError.unauthorized(
        'Access token has expired. Please refresh your session.',
        'TOKEN_EXPIRED'
      );
    }
    throw AppError.unauthorized('Access token is invalid or corrupt.', 'INVALID_TOKEN');
  }

  // Verify that the user still exists and is active in the database
  const user = await User.findById(decoded.sub).select('-passwordHash');

  if (!user) {
    throw AppError.unauthorized(
      'The user associated with this token no longer exists.',
      'USER_NOT_FOUND'
    );
  }

  if (!user.isActive) {
    throw AppError.forbidden(
      'Your account has been deactivated. Please contact the shop owner.',
      'ACCOUNT_DEACTIVATED'
    );
  }

  // Attach verified user and shop identifier to request object
  req.user = user;
  req.shopId = user.shopId;

  next();
});

export default authenticate;
