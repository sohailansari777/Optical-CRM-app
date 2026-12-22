import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import env from '../../config/env.js';
import { Shop } from './shop.model.js';
import { AppError } from '../../utils/app-error.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const UPLOADS_DIR = path.resolve(__dirname, '../../public/uploads/logos');

const ALLOWED_MIME_TYPES = new Set([
  'image/png',
  'image/jpeg',
  'image/jpg',
  'image/webp',
]);

const MAX_LOGO_SIZE_BYTES = 1024 * 1024; // 1 MB limit

export class ShopService {
  constructor() {
    this._ensureUploadDirExists();
  }

  _ensureUploadDirExists() {
    try {
      if (!fs.existsSync(UPLOADS_DIR)) {
        fs.mkdirSync(UPLOADS_DIR, { recursive: true });
      }
    } catch (err) {
      // Ignore in read-only / restricted environments
    }
  }

  /**
   * Retrieve active shop branding for public unauthenticated views (Login, Register)
   */
  async getPublicBranding() {
    const shop = await Shop.findOne().sort({ updatedAt: -1, createdAt: -1 });
    if (!shop) {
      return {
        shopName: '',
        logoUrl: '',
        hasCustomLogo: false,
      };
    }
    return {
      shopId: shop._id,
      shopName: shop.name || '',
      logoUrl: shop.logoUrl || '',
      hasCustomLogo: Boolean(shop.logoUrl && shop.logoUrl.trim().length > 0),
    };
  }

  async getShopById(shopId) {
    const shop = await Shop.findById(shopId);
    if (!shop) {
      throw AppError.notFound('Shop not found.', 'SHOP_NOT_FOUND');
    }
    return shop;
  }

  async updateShop(shopId, updateData) {
    // Prevent overriding sensitive system fields
    delete updateData._id;
    delete updateData.createdAt;
    delete updateData.updatedAt;

    const updated = await Shop.findByIdAndUpdate(
      shopId,
      { $set: updateData },
      { new: true, runValidators: true }
    );

    if (!updated) {
      throw AppError.notFound('Shop not found.', 'SHOP_NOT_FOUND');
    }

    return updated;
  }

  /**
   * Delete existing custom logo file from disk if it was saved locally
   */
  async _deleteOldLogoFile(shop) {
    if (shop?.logoUrl && shop.logoUrl.startsWith('/uploads/logos/')) {
      const fileName = path.basename(shop.logoUrl);
      const filePath = path.join(UPLOADS_DIR, fileName);
      try {
        if (fs.existsSync(filePath)) {
          await fs.promises.unlink(filePath);
        }
      } catch (err) {
        // Log or silently ignore error deleting old logo
      }
    }
  }

  /**
   * Save uploaded logo buffer to disk and update shop record
   */
  async saveLogoBuffer(shopId, { buffer, mimeType, originalName = 'logo' }) {
    if (!buffer || buffer.length === 0) {
      throw AppError.badRequest('No image data provided for logo upload.', 'INVALID_LOGO');
    }

    if (buffer.length > MAX_LOGO_SIZE_BYTES) {
      throw AppError.badRequest(
        `Logo file exceeds maximum size of 1 MB (${(buffer.length / 1024 / 1024).toFixed(2)} MB uploaded).`,
        'LOGO_SIZE_EXCEEDED'
      );
    }

    const normalizedMime = (mimeType || '').toLowerCase();
    if (!ALLOWED_MIME_TYPES.has(normalizedMime)) {
      throw AppError.badRequest(
        `Unsupported logo format (${mimeType || 'unknown'}). Supported formats: PNG, JPG/JPEG, WebP.`,
        'INVALID_LOGO_FORMAT'
      );
    }

    let ext = '.png';
    if (normalizedMime === 'image/jpeg' || normalizedMime === 'image/jpg') ext = '.jpg';
    else if (normalizedMime === 'image/webp') ext = '.webp';
    else if (normalizedMime === 'image/png') ext = '.png';

    const shop = await this.getShopById(shopId);
    await this._deleteOldLogoFile(shop);

    // In cloud production (e.g. Render ephemeral disk), persist validated data URI directly in MongoDB
    if (env.NODE_ENV === 'production') {
      const logoUrl = `data:${normalizedMime};base64,${buffer.toString('base64')}`;
      return this.updateShop(shopId, { logoUrl });
    }

    try {
      this._ensureUploadDirExists();
      const fileName = `logo-${shopId}-${Date.now()}${ext}`;
      const filePath = path.join(UPLOADS_DIR, fileName);

      await fs.promises.writeFile(filePath, buffer);

      const logoUrl = `/uploads/logos/${fileName}`;
      return this.updateShop(shopId, { logoUrl });
    } catch (_) {
      // Fallback to MongoDB data URI if disk is read-only / non-writable
      const logoUrl = `data:${normalizedMime};base64,${buffer.toString('base64')}`;
      return this.updateShop(shopId, { logoUrl });
    }
  }

  /**
   * Save logo provided as base64 string (data URI or raw base64)
   */
  async saveLogoBase64(shopId, base64String) {
    if (!base64String || typeof base64String !== 'string') {
      throw AppError.badRequest('Base64 image string is required.', 'INVALID_LOGO_BASE64');
    }

    let mimeType = 'image/png';
    let base64Data = base64String.trim();

    // Parse Data URI if present: data:image/png;base64,....
    const dataUriMatch = base64Data.match(/^data:([a-zA-Z0-9]+\/[a-zA-Z0-9-.+]+);base64,([\s\S]+)$/);
    if (dataUriMatch) {
      mimeType = dataUriMatch[1];
      base64Data = dataUriMatch[2].replace(/\s+/g, '');
    } else {
      base64Data = base64Data.replace(/\s+/g, '');
    }

    const buffer = Buffer.from(base64Data, 'base64');
    return this.saveLogoBuffer(shopId, { buffer, mimeType });
  }

  /**
   * Remove shop logo and clean up disk storage
   */
  async removeLogo(shopId) {
    const shop = await this.getShopById(shopId);
    await this._deleteOldLogoFile(shop);
    return this.updateShop(shopId, { logoUrl: '' });
  }
}

export const shopService = new ShopService();
export default shopService;

