import { asyncHandler } from '../../utils/async-handler.js';
import { sendSuccess } from '../../utils/response.js';
import userService from './user.service.js';

export class UserController {
  listUsers = asyncHandler(async (req, res) => {
    const users = await userService.listShopUsers(req.shopId);
    return sendSuccess(res, 200, users, 'Shop users retrieved successfully');
  });

  getUser = asyncHandler(async (req, res) => {
    const user = await userService.getUserById(req.params.id, req.shopId);
    return sendSuccess(res, 200, user, 'User retrieved successfully');
  });

  sendEmailOtp = asyncHandler(async (req, res) => {
    const result = await userService.sendStaffEmailOtp(req.shopId, req.body);
    return sendSuccess(res, 200, result, 'Verification OTP processed successfully');
  });

  verifyEmailOtp = asyncHandler(async (req, res) => {
    const result = await userService.verifyStaffEmailOtp(req.shopId, req.body);
    return sendSuccess(res, 200, result, 'Staff email verified successfully');
  });

  createUser = asyncHandler(async (req, res) => {
    const created = await userService.createShopStaff(req.shopId, req.body);
    return sendSuccess(res, 201, created, 'New team member created successfully');
  });

  updateProfile = asyncHandler(async (req, res) => {
    const updated = await userService.updateOwnProfile(req.user._id, req.body);
    return sendSuccess(res, 200, updated, 'Profile updated successfully');
  });

  updateUserStatus = asyncHandler(async (req, res) => {
    const updated = await userService.setUserStatus(
      req.params.id,
      req.shopId,
      req.body.isActive,
      req.user._id
    );
    return sendSuccess(res, 200, updated, 'User status updated successfully');
  });

  changePassword = asyncHandler(async (req, res) => {
    const result = await userService.changePassword(req.user._id, req.body);
    return sendSuccess(res, 200, result, 'Password changed successfully');
  });
}

export const userController = new UserController();
export default userController;
