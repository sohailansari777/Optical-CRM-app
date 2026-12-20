import { asyncHandler } from '../../utils/async-handler.js';
import { sendSuccess } from '../../utils/response.js';
import setupService from './setup.service.js';

export class SetupController {
  /**
   * GET /api/v1/setup/status
   * Check if OptiManager has already been initialized
   */
  getStatus = asyncHandler(async (req, res) => {
    const status = await setupService.getStatus();
    return sendSuccess(res, 200, status, 'Setup status retrieved successfully');
  });

  /**
   * POST /api/v1/setup/owner
   * Bootstraps the primary shop and owner account
   */
  initializeOwner = asyncHandler(async (req, res) => {
    // Check if secret was passed in header as fallback
    const setupSecret = req.body.setupSecret || req.headers['x-setup-secret'];
    const payload = {
      ...req.body,
      setupSecret,
    };

    const result = await setupService.initializeOwner(payload);
    return sendSuccess(
      res,
      201,
      result,
      'OptiManager initialized successfully. You may now log in with the owner credentials.'
    );
  });
}

export const setupController = new SetupController();
export default setupController;
