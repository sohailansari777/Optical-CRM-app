import { Frame } from './frame.model.js';
import { StockLog } from './stock-log.model.js';
import { AuditLog } from '../audit/audit-log.model.js';
import { AppError } from '../../utils/app-error.js';
import { sendSuccess } from '../../utils/response.js';

export const inventoryController = {
  // GET /api/v1/inventory/frames — List all frames
  async listFrames(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { search, category, lowStockOnly } = req.query;

      const query = { shopId };
      if (search && search.trim()) {
        const regex = new RegExp(search.trim(), 'i');
        query.$or = [
          { name: regex },
          { brand: regex },
          { sku: regex },
          { barcode: regex },
          { modelNumber: regex },
          { color: regex },
          { supplier: regex },
        ];
      }
      if (category && category !== 'All') {
        query.category = category;
      }

      let frames = await Frame.find(query).sort({ createdAt: -1 });
      if (lowStockOnly === 'true') {
        frames = frames.filter((f) => f.isLowStock || f.isOutOfStock);
      }

      return sendSuccess(res, 200, { frames, count: frames.length });
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/inventory/frames/:id — Get single frame
  async getFrameById(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const frame = await Frame.findOne({ _id: req.params.id, shopId });
      if (!frame) {
        throw AppError.notFound('Frame not found in this shop.', 'FRAME_NOT_FOUND');
      }
      return sendSuccess(res, 200, { frame });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/inventory/frames — Create a new frame
  async createFrame(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const {
        name,
        brand,
        modelNumber,
        seriesNumber,
        sku,
        barcode,
        category,
        type,
        color,
        size,
        material,
        image,
        supplier,
        purchasePrice,
        sellingPrice,
        stockQuantity,
        minStockAlert,
        minimumStock,
        reorderThreshold,
      } = req.body;

      if (!name || !name.trim()) throw AppError.badRequest('Frame name is required.', 'NAME_REQUIRED');
      if (!brand || !brand.trim()) throw AppError.badRequest('Brand is required.', 'BRAND_REQUIRED');
      if (!sku || !sku.trim()) throw AppError.badRequest('SKU is required.', 'SKU_REQUIRED');
      if (purchasePrice === undefined || purchasePrice === null) {
        throw AppError.badRequest('Purchase price is required.', 'PURCHASE_PRICE_REQUIRED');
      }
      if (sellingPrice === undefined || sellingPrice === null) {
        throw AppError.badRequest('Selling price is required.', 'SELLING_PRICE_REQUIRED');
      }

      const numPurchase = Number(purchasePrice);
      const numSelling = Number(sellingPrice);
      if (isNaN(numPurchase) || numPurchase < 0) {
        throw AppError.badRequest('Purchase price cannot be negative.', 'INVALID_PURCHASE_PRICE');
      }
      if (isNaN(numSelling) || numSelling < 0) {
        throw AppError.badRequest('Selling price cannot be negative.', 'INVALID_SELLING_PRICE');
      }

      const cleanSku = sku.trim().toUpperCase();

      // Check for duplicate SKU in this shop
      const existing = await Frame.findOne({ shopId, sku: cleanSku });
      if (existing) {
        throw AppError.conflict(
          `A frame with SKU "${cleanSku}" already exists in this shop.`,
          'DUPLICATE_SKU'
        );
      }

      const initialStock = Math.max(0, Number(stockQuantity) || 0);
      const alertLimit = minStockAlert !== undefined ? Number(minStockAlert) : (minimumStock !== undefined ? Number(minimumStock) : (reorderThreshold !== undefined ? Number(reorderThreshold) : 5));

      const frame = await Frame.create({
        shopId,
        name: name.trim(),
        brand: brand.trim(),
        modelNumber: (modelNumber || seriesNumber || '').trim(),
        sku: cleanSku,
        barcode: barcode ? barcode.trim() : '',
        category: category || type || 'Full Rim',
        color: color ? color.trim() : '',
        size: size ? size.trim() : '',
        material: material ? material.trim() : 'Acetate',
        image: image ? image.trim() : '',
        supplier: supplier ? supplier.trim() : '',
        purchasePrice: numPurchase,
        sellingPrice: numSelling,
        stockQuantity: initialStock,
        minStockAlert: isNaN(alertLimit) || alertLimit < 0 ? 5 : alertLimit,
      });

      // Create initial stock log entry
      if (initialStock > 0) {
        await StockLog.create({
          shopId,
          productName: frame.name,
          category: 'Frame',
          type: 'STOCK ADD',
          quantityChanged: initialStock,
          previousStock: 0,
          newStock: initialStock,
          reason: 'Initial Inventory Entry',
          createdBy: req.user.name || 'Owner',
        });
      }

      return sendSuccess(res, 201, { frame, message: 'Frame added to inventory successfully.' });
    } catch (err) {
      if (err.code === 11000) {
        return next(AppError.conflict('A frame with this SKU already exists.', 'DUPLICATE_SKU'));
      }
      next(err);
    }
  },

  // PATCH /api/v1/inventory/frames/:id — Update frame details
  async updateFrame(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const frame = await Frame.findOne({ _id: req.params.id, shopId });
      if (!frame) {
        throw AppError.notFound('Frame not found in this shop.', 'FRAME_NOT_FOUND');
      }

      const {
        name,
        brand,
        modelNumber,
        seriesNumber,
        sku,
        barcode,
        category,
        type,
        color,
        size,
        material,
        image,
        supplier,
        purchasePrice,
        sellingPrice,
        minStockAlert,
        minimumStock,
        reorderThreshold,
      } = req.body;

      if (sku && sku.trim().toUpperCase() !== frame.sku) {
        const cleanSku = sku.trim().toUpperCase();
        const duplicate = await Frame.findOne({
          shopId,
          sku: cleanSku,
          _id: { $ne: frame._id },
        });
        if (duplicate) {
          throw AppError.conflict(
            `Another frame already has SKU "${cleanSku}".`,
            'DUPLICATE_SKU'
          );
        }
        frame.sku = cleanSku;
      }

      if (name) frame.name = name.trim();
      if (brand) frame.brand = brand.trim();
      if (modelNumber !== undefined || seriesNumber !== undefined) {
        frame.modelNumber = (modelNumber || seriesNumber || '').trim();
      }
      if (barcode !== undefined) frame.barcode = barcode.trim();
      if (category || type) frame.category = category || type;
      if (color !== undefined) frame.color = color.trim();
      if (size !== undefined) frame.size = size.trim();
      if (material !== undefined) frame.material = material.trim();
      if (image !== undefined) frame.image = image.trim();
      if (supplier !== undefined) frame.supplier = supplier.trim();

      if (purchasePrice !== undefined) {
        const numPurchase = Number(purchasePrice);
        if (isNaN(numPurchase) || numPurchase < 0) {
          throw AppError.badRequest('Purchase price cannot be negative.', 'INVALID_PURCHASE_PRICE');
        }
        frame.purchasePrice = numPurchase;
      }

      if (sellingPrice !== undefined) {
        const numSelling = Number(sellingPrice);
        if (isNaN(numSelling) || numSelling < 0) {
          throw AppError.badRequest('Selling price cannot be negative.', 'INVALID_SELLING_PRICE');
        }
        frame.sellingPrice = numSelling;
      }

      const alertVal = minStockAlert !== undefined ? minStockAlert : (minimumStock !== undefined ? minimumStock : reorderThreshold);
      if (alertVal !== undefined) {
        const parsedAlert = Number(alertVal);
        if (!isNaN(parsedAlert) && parsedAlert >= 0) {
          frame.minStockAlert = parsedAlert;
        }
      }

      await frame.save();
      return sendSuccess(res, 200, { frame, message: 'Frame details updated successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/inventory/frames/:id/stock — Adjust stock quantity
  async adjustStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const frame = await Frame.findOne({ _id: req.params.id, shopId });
      if (!frame) {
        throw AppError.notFound('Frame not found in this shop.', 'FRAME_NOT_FOUND');
      }

      const { newQuantity, reason } = req.body;
      if (newQuantity === undefined || isNaN(newQuantity) || Number(newQuantity) < 0) {
        throw AppError.badRequest('Valid non-negative new quantity is required.', 'INVALID_QUANTITY');
      }

      const qty = Number(newQuantity);
      const prevQty = frame.stockQuantity;
      const diff = qty - prevQty;

      frame.stockQuantity = qty;
      await frame.save();

      await StockLog.create({
        shopId,
        productName: frame.name,
        category: 'Frame',
        type: diff > 0 ? 'STOCK ADD' : 'ADJUSTMENT',
        quantityChanged: diff,
        previousStock: prevQty,
        newStock: qty,
        reason: reason || 'Manual Stock Adjustment',
        createdBy: req.user.name || 'Staff',
      });

      return sendSuccess(res, 200, { frame, message: 'Stock adjusted successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // DELETE /api/v1/inventory/frames/:id — Delete frame (Authorized with audit log)
  async deleteFrame(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const frame = await Frame.findOneAndDelete({ _id: req.params.id, shopId });
      if (!frame) {
        throw AppError.notFound('Frame not found in this shop.', 'FRAME_NOT_FOUND');
      }

      // Record immutable audit log
      await AuditLog.create({
        shopId,
        action: 'FRAME_DELETED',
        targetType: 'Frame',
        targetId: frame._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: req.body?.reason || 'Frame removed from inventory',
        details: {
          name: frame.name,
          sku: frame.sku,
          brand: frame.brand,
          lastStockQuantity: frame.stockQuantity,
        },
      });

      // Record stock movement log
      await StockLog.create({
        shopId,
        productName: frame.name,
        category: 'Frame',
        type: 'ADJUSTMENT',
        quantityChanged: -frame.stockQuantity,
        previousStock: frame.stockQuantity,
        newStock: 0,
        reason: 'Frame record deleted from inventory',
        createdBy: req.user.name || 'Owner',
      });

      return sendSuccess(res, 200, { message: 'Frame removed from inventory.', id: frame._id });
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/inventory/stock-logs — List audit stock logs
  async listStockLogs(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const logs = await StockLog.find({ shopId }).sort({ createdAt: -1 }).limit(100);
      return sendSuccess(res, 200, { logs, count: logs.length });
    } catch (err) {
      next(err);
    }
  },
};
