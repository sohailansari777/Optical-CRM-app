import { Router } from 'express';
import multer from 'multer';
import { shopController } from './shop.controller.js';
import { updateShopSchema } from './shop.validation.js';
import { authenticate } from '../../middlewares/authenticate.js';
import { authorize } from '../../middlewares/authorize.js';
import { validateRequest } from '../../middlewares/validate-request.js';

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 1024 * 1024 }, // 1 MB
});

const router = Router();

// Public branding endpoint for Login and Register pages
router.get('/public-branding', shopController.getPublicBranding);

router.use(authenticate);

router.get('/current', shopController.getCurrentShop);
router.patch(
  '/current',
  authorize(['owner']),
  validateRequest(updateShopSchema),
  shopController.updateCurrentShop
);

router.post(
  '/current/logo',
  authorize(['owner']),
  (req, res, next) => {
    upload.single('logo')(req, res, (err) => {
      if (err) {
        if (err.code === 'LIMIT_FILE_SIZE') {
          return res.status(400).json({
            success: false,
            statusCode: 400,
            error: {
              code: 'LOGO_SIZE_EXCEEDED',
              message: 'Logo file exceeds maximum size of 1 MB.',
            },
          });
        }
        return next(err);
      }
      next();
    });
  },
  shopController.uploadLogo
);

router.delete(
  '/current/logo',
  authorize(['owner']),
  shopController.removeLogo
);

export default router;

