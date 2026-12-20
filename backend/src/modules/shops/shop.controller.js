import { asyncHandler } from '../../utils/async-handler.js';
import { sendSuccess } from '../../utils/response.js';
import shopService from './shop.service.js';

export class ShopController {
  getPublicBranding = asyncHandler(async (req, res) => {
    const branding = await shopService.getPublicBranding();
    return sendSuccess(res, 200, branding, 'Public shop branding retrieved');
  });

  getCurrentShop = asyncHandler(async (req, res) => {
    const shop = await shopService.getShopById(req.shopId);
    return sendSuccess(res, 200, shop, 'Shop profile retrieved');
  });

  updateCurrentShop = asyncHandler(async (req, res) => {
    const updated = await shopService.updateShop(req.shopId, req.body);
    return sendSuccess(res, 200, updated, 'Shop profile updated successfully');
  });

  uploadLogo = asyncHandler(async (req, res) => {
    let updated;
    if (req.file) {
      updated = await shopService.saveLogoBuffer(req.shopId, {
        buffer: req.file.buffer,
        mimeType: req.file.mimetype,
        originalName: req.file.originalname,
      });
    } else if (req.body?.image || req.body?.logo || req.body?.data) {
      const base64Data = req.body.image || req.body.logo || req.body.data;
      updated = await shopService.saveLogoBase64(req.shopId, base64Data);
    } else {
      return res.status(400).json({
        success: false,
        statusCode: 400,
        error: {
          code: 'NO_IMAGE_PROVIDED',
          message: 'Please provide a logo image file or base64 image data.',
        },
      });
    }

    return sendSuccess(res, 200, updated, 'Shop logo uploaded successfully');
  });

  removeLogo = asyncHandler(async (req, res) => {
    const updated = await shopService.removeLogo(req.shopId);
    return sendSuccess(res, 200, updated, 'Shop logo removed successfully');
  });
}

export const shopController = new ShopController();
export default shopController;
