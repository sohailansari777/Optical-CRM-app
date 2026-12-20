import { asyncHandler } from '../../utils/async-handler.js';
import { sendSuccess } from '../../utils/response.js';
import authService from './auth.service.js';

export class AuthController {
  register = asyncHandler(async (req, res) => {
    const { fullName, shopName, email, password, mobile, idToken, firebaseUid } = req.body;
    const userAgent = req.headers['user-agent'] || '';
    const ipAddress = req.ip || req.socket?.remoteAddress || '';

    const result = await authService.register({
      fullName,
      shopName,
      email,
      password,
      mobile,
      idToken,
      firebaseUid,
      userAgent,
      ipAddress,
    });

    return sendSuccess(res, 201, result, 'Account registered successfully');
  });

  login = asyncHandler(async (req, res) => {
    const { email, password } = req.body;
    const userAgent = req.headers['user-agent'] || '';
    const ipAddress = req.ip || req.socket?.remoteAddress || '';

    const result = await authService.login({
      email,
      password,
      userAgent,
      ipAddress,
    });

    return sendSuccess(res, 200, result, 'Login successful');
  });

  firebaseLogin = asyncHandler(async (req, res) => {
    const { idToken } = req.body;
    const userAgent = req.headers['user-agent'] || '';
    const ipAddress = req.ip || req.socket?.remoteAddress || '';

    const result = await authService.loginWithFirebase({
      idToken,
      userAgent,
      ipAddress,
    });

    return sendSuccess(res, 200, result, 'Firebase authentication successful');
  });

  googleLogin = asyncHandler(async (req, res) => {
    const { idToken, accessToken, code, redirectUri } = req.body;
    const userAgent = req.headers['user-agent'] || '';
    const ipAddress = req.ip || req.socket?.remoteAddress || '';

    const result = await authService.loginWithGoogle({
      idToken,
      accessToken,
      code,
      redirectUri,
      userAgent,
      ipAddress,
    });

    return sendSuccess(res, 200, result, 'Google authentication successful');
  });

  forgotPassword = asyncHandler(async (req, res) => {
    const { email } = req.body;
    const result = await authService.requestPasswordReset({ email });
    return sendSuccess(res, 200, result, result.message);
  });

  verifyResetOtp = asyncHandler(async (req, res) => {
    const { email, otp } = req.body;
    const result = await authService.verifyPasswordResetOtp({ email, otp });
    return sendSuccess(res, 200, result, 'Verification code is valid');
  });

  resetPassword = asyncHandler(async (req, res) => {
    const { email, otp, newPassword } = req.body;
    const result = await authService.resetPassword({ email, otp, newPassword });
    return sendSuccess(res, 200, result, result.message);
  });

  refresh = asyncHandler(async (req, res) => {
    const { refreshToken } = req.body;
    const userAgent = req.headers['user-agent'] || '';
    const ipAddress = req.ip || req.socket?.remoteAddress || '';

    const result = await authService.refreshSession({
      refreshToken,
      userAgent,
      ipAddress,
    });

    return sendSuccess(res, 200, result, 'Session refreshed successfully');
  });

  logout = asyncHandler(async (req, res) => {
    const { refreshToken } = req.body;
    const result = await authService.logout({ refreshToken });
    return sendSuccess(res, 200, result, 'Logout successful');
  });

  logoutAll = asyncHandler(async (req, res) => {
    const userId = req.user._id;
    const result = await authService.logoutAll(userId);
    return sendSuccess(res, 200, result, 'All sessions logged out successfully');
  });

  getMe = asyncHandler(async (req, res) => {
    const userId = req.user._id;
    const result = await authService.getCurrentUser(userId);
    return sendSuccess(res, 200, result, 'Current user profile retrieved successfully');
  });
}

export const authController = new AuthController();
export default authController;
