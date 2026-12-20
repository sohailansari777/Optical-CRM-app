import { LensSection } from './lens-section.model.js';
import { LensStock } from './lens-stock.model.js';
import { StockLog } from '../inventory/stock-log.model.js';
import { AuditLog } from '../audit/audit-log.model.js';
import { AppError } from '../../utils/app-error.js';
import { sendSuccess } from '../../utils/response.js';

// Helper to synchronize LensStock records from section rows
async function syncRowsToLensStock(shopId, section) {
  if (!section.rows || section.rows.length === 0) return;

  const cols = section.columns || [];
  // Find column IDs
  const nameCol = cols.find((c) => c.name.toLowerCase().includes('name') || c.columnId.endsWith('_name'))?.columnId || 'col_name';
  const sphCol = cols.find((c) => c.name.toLowerCase() === 'sph' || c.columnId.endsWith('_sph'))?.columnId;
  const cylCol = cols.find((c) => c.name.toLowerCase() === 'cyl' || c.columnId.endsWith('_cyl'))?.columnId;
  const addCol = cols.find((c) => c.name.toLowerCase() === 'add' || c.columnId.endsWith('_add'))?.columnId;
  const priceCol = cols.find((c) => c.name.toLowerCase().includes('selling') || c.name.toLowerCase().includes('price') || c.columnId.endsWith('_price'))?.columnId;
  const costCol = cols.find((c) => c.name.toLowerCase().includes('purchase') || c.name.toLowerCase().includes('cost') || c.columnId.endsWith('_cost'))?.columnId;
  const stockCol = cols.find((c) => c.type === 'stock' || c.name.toLowerCase().includes('stock') || c.columnId.endsWith('_stock'))?.columnId;
  const skuCol = cols.find((c) => c.name.toLowerCase().includes('sku') || c.columnId.endsWith('_sku'))?.columnId;
  const supplierCol = cols.find((c) => c.name.toLowerCase().includes('supplier') || c.columnId.endsWith('_supplier'))?.columnId;

  for (const r of section.rows) {
    const rawCells = r.cells instanceof Map ? Object.fromEntries(r.cells) : (r.cells || {});
    const lensName = rawCells[nameCol] || rawCells['name'] || '';
    if (!lensName || !String(lensName).trim()) continue;

    const sphVal = sphCol ? rawCells[sphCol] || '' : '';
    const cylVal = cylCol ? rawCells[cylCol] || '' : '';
    const addVal = addCol ? rawCells[addCol] || '' : '';
    const sellingPrice = priceCol ? (Number(rawCells[priceCol]) || 0) : 0;
    const purchasePrice = costCol ? (Number(rawCells[costCol]) || 0) : 0;
    const stockQty = stockCol ? (Number(rawCells[stockCol]) || 0) : 0;
    const skuVal = skuCol ? rawCells[skuCol] || '' : '';
    const supplierVal = supplierCol ? rawCells[supplierCol] || '' : '';

    await LensStock.findOneAndUpdate(
      { shopId, rowId: r.rowId },
      {
        $set: {
          shopId,
          sectionId: section._id,
          rowId: r.rowId,
          boxNumber: section.boxNumber || section.name,
          name: String(lensName).trim(),
          lensType: section.category || section.name,
          coating: section.name.includes('Blue') ? 'Blue Cut' : (section.name.includes('Green') ? 'Green AR' : 'Standard'),
          sph: sphVal,
          cyl: cylVal,
          add: addVal,
          sellingPrice: sellingPrice > 0 ? sellingPrice : 1500,
          purchasePrice: purchasePrice >= 0 ? purchasePrice : 0,
          quantity: stockQty >= 0 ? stockQty : 0,
          sku: skuVal,
          supplier: supplierVal,
        },
      },
      { upsert: true, new: true }
    );
  }
}

export const lensController = {
  // ==========================================
  // SECTION ENDPOINTS (Excel-like dynamic table)
  // ==========================================

  // GET /api/v1/lenses/sections — List sections
  async listSections(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const sections = await LensSection.find({ shopId }).sort({ createdAt: 1 });

      return sendSuccess(res, 200, { sections, count: sections.length });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/lenses/sections — Create section
  async createSection(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { name, boxNumber, category, columns, rows } = req.body;

      if (!name || !name.trim()) {
        throw AppError.badRequest('Section name is required.', 'NAME_REQUIRED');
      }

      const cleanName = name.trim();
      const existing = await LensSection.findOne({ shopId, name: cleanName });
      if (existing) {
        throw AppError.conflict(`Section "${cleanName}" already exists.`, 'DUPLICATE_SECTION');
      }

      const defaultColumns = [
        { columnId: 'col_idx', name: 'No.', type: 'number', required: false },
        { columnId: 'col_name', name: 'Lens Name', type: 'text', required: true },
        { columnId: 'col_sph', name: 'SPH', type: 'text', required: false },
        { columnId: 'col_cyl', name: 'CYL', type: 'text', required: false },
        { columnId: 'col_price', name: 'Selling Price (₹)', type: 'currency', required: false },
        { columnId: 'col_stock', name: 'Stock Quantity', type: 'stock', required: false, isStockLinked: true },
      ];

      const section = await LensSection.create({
        shopId,
        name: cleanName,
        boxNumber: boxNumber ? String(boxNumber).trim() : cleanName,
        category: category ? String(category).trim() : 'General',
        columns: columns && columns.length ? columns : defaultColumns,
        rows: rows || [],
      });

      if (section.rows && section.rows.length > 0) {
        await syncRowsToLensStock(shopId, section);
      }

      return sendSuccess(res, 201, { section, message: 'Lens section created successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/lenses/sections/:id — Get section by ID
  async getSectionById(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const section = await LensSection.findOne({ _id: req.params.id, shopId });
      if (!section) {
        throw AppError.notFound('Lens section not found in this shop.', 'SECTION_NOT_FOUND');
      }
      return sendSuccess(res, 200, { section });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/lenses/sections/:id — Update section columns or rows
  async updateSection(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const section = await LensSection.findOne({ _id: req.params.id, shopId });
      if (!section) {
        throw AppError.notFound('Lens section not found in this shop.', 'SECTION_NOT_FOUND');
      }

      const { name, boxNumber, category, columns, rows } = req.body;
      if (name) section.name = name.trim();
      if (boxNumber !== undefined) section.boxNumber = String(boxNumber).trim();
      if (category !== undefined) section.category = String(category).trim();
      if (columns) section.columns = columns;
      if (rows) section.rows = rows;

      await section.save();

      // Synchronize rows with LensStock collection
      await syncRowsToLensStock(shopId, section);

      return sendSuccess(res, 200, { section, message: 'Lens section updated successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // DELETE /api/v1/lenses/sections/:id — Delete section
  async deleteSection(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const section = await LensSection.findOneAndDelete({ _id: req.params.id, shopId });
      if (!section) {
        throw AppError.notFound('Lens section not found in this shop.', 'SECTION_NOT_FOUND');
      }

      // Also clean up linked LensStock rows
      await LensStock.deleteMany({ shopId, sectionId: section._id });

      await AuditLog.create({
        shopId,
        action: 'LENS_SECTION_DELETED',
        targetType: 'LensSection',
        targetId: section._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: 'Lens section and its stock spreadsheet removed',
        details: { name: section.name, boxNumber: section.boxNumber },
      });

      return sendSuccess(res, 200, { message: 'Lens section deleted.', id: section._id });
    } catch (err) {
      next(err);
    }
  },

  // ==========================================
  // DIRECT LENS STOCK CRUD ENDPOINTS
  // ==========================================

  // GET /api/v1/lenses/stock — List & search lens stock records
  async listLensStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { search, boxNumber, lensType, coating, lowStockOnly } = req.query;

      const query = { shopId };
      if (search && search.trim()) {
        const regex = new RegExp(search.trim(), 'i');
        query.$or = [
          { name: regex },
          { lensType: regex },
          { coating: regex },
          { boxNumber: regex },
          { sku: regex },
          { supplier: regex },
        ];
      }
      if (boxNumber && boxNumber !== 'All') {
        query.boxNumber = new RegExp(boxNumber.trim(), 'i');
      }
      if (lensType && lensType !== 'All') {
        query.lensType = new RegExp(lensType.trim(), 'i');
      }
      if (coating && coating !== 'All') {
        query.coating = new RegExp(coating.trim(), 'i');
      }

      let lenses = await LensStock.find(query).sort({ createdAt: -1 });
      if (lowStockOnly === 'true') {
        lenses = lenses.filter((l) => l.isLowStock || l.isOutOfStock);
      }

      return sendSuccess(res, 200, { lenses, count: lenses.length });
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/lenses/stock/:id — Retrieve single lens stock record
  async getLensStockById(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const lens = await LensStock.findOne({ _id: req.params.id, shopId });
      if (!lens) {
        throw AppError.notFound('Lens stock record not found in this shop.', 'LENS_NOT_FOUND');
      }
      return sendSuccess(res, 200, { lens });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/lenses/stock — Create a new lens stock record
  async createLensStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const {
        name,
        lensType,
        coating,
        sph,
        cyl,
        add,
        quantity,
        minStockAlert,
        minimumStock,
        reorderThreshold,
        purchasePrice,
        sellingPrice,
        supplier,
        sku,
        boxNumber,
        sectionId,
        rowId,
      } = req.body;

      if (!name || !name.trim()) {
        throw AppError.badRequest('Lens name is required.', 'NAME_REQUIRED');
      }
      if (sellingPrice === undefined || sellingPrice === null) {
        throw AppError.badRequest('Selling price is required.', 'SELLING_PRICE_REQUIRED');
      }

      const numSelling = Number(sellingPrice);
      const numPurchase = purchasePrice !== undefined ? Number(purchasePrice) : 0;
      if (isNaN(numSelling) || numSelling < 0) {
        throw AppError.badRequest('Selling price cannot be negative.', 'INVALID_SELLING_PRICE');
      }
      if (isNaN(numPurchase) || numPurchase < 0) {
        throw AppError.badRequest('Purchase price cannot be negative.', 'INVALID_PURCHASE_PRICE');
      }

      const initialQty = Math.max(0, Number(quantity) || 0);
      const alertLimit = minStockAlert !== undefined ? Number(minStockAlert) : (minimumStock !== undefined ? Number(minimumStock) : (reorderThreshold !== undefined ? Number(reorderThreshold) : 5));

      const lens = await LensStock.create({
        shopId,
        name: name.trim(),
        lensType: lensType ? lensType.trim() : 'Single Vision',
        coating: coating ? coating.trim() : '',
        sph: sph !== undefined ? String(sph).trim() : '',
        cyl: cyl !== undefined ? String(cyl).trim() : '',
        add: add !== undefined ? String(add).trim() : '',
        quantity: initialQty,
        minStockAlert: isNaN(alertLimit) || alertLimit < 0 ? 5 : alertLimit,
        purchasePrice: numPurchase,
        sellingPrice: numSelling,
        supplier: supplier ? supplier.trim() : '',
        sku: sku ? sku.trim().toUpperCase() : '',
        boxNumber: boxNumber ? boxNumber.trim() : '',
        sectionId: sectionId || null,
        rowId: rowId || `row_${Date.now()}`,
      });

      if (initialQty > 0) {
        await StockLog.create({
          shopId,
          productName: lens.name,
          category: 'Lens',
          type: 'STOCK ADD',
          quantityChanged: initialQty,
          previousStock: 0,
          newStock: initialQty,
          reason: 'Initial Lens Stock Entry',
          createdBy: req.user.name || 'Owner',
        });
      }

      return sendSuccess(res, 201, { lens, message: 'Lens stock record created successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/lenses/stock/:id — Update lens stock fields
  async updateLensStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const lens = await LensStock.findOne({ _id: req.params.id, shopId });
      if (!lens) {
        throw AppError.notFound('Lens stock record not found in this shop.', 'LENS_NOT_FOUND');
      }

      const {
        name,
        lensType,
        coating,
        sph,
        cyl,
        add,
        minStockAlert,
        minimumStock,
        reorderThreshold,
        purchasePrice,
        sellingPrice,
        supplier,
        sku,
        boxNumber,
      } = req.body;

      if (name) lens.name = name.trim();
      if (lensType !== undefined) lens.lensType = lensType.trim();
      if (coating !== undefined) lens.coating = coating.trim();
      if (sph !== undefined) lens.sph = String(sph).trim();
      if (cyl !== undefined) lens.cyl = String(cyl).trim();
      if (add !== undefined) lens.add = String(add).trim();
      if (supplier !== undefined) lens.supplier = supplier.trim();
      if (sku !== undefined) lens.sku = sku.trim().toUpperCase();
      if (boxNumber !== undefined) lens.boxNumber = boxNumber.trim();

      if (purchasePrice !== undefined) {
        const numPurchase = Number(purchasePrice);
        if (isNaN(numPurchase) || numPurchase < 0) {
          throw AppError.badRequest('Purchase price cannot be negative.', 'INVALID_PURCHASE_PRICE');
        }
        lens.purchasePrice = numPurchase;
      }

      if (sellingPrice !== undefined) {
        const numSelling = Number(sellingPrice);
        if (isNaN(numSelling) || numSelling < 0) {
          throw AppError.badRequest('Selling price cannot be negative.', 'INVALID_SELLING_PRICE');
        }
        lens.sellingPrice = numSelling;
      }

      const alertVal = minStockAlert !== undefined ? minStockAlert : (minimumStock !== undefined ? minimumStock : reorderThreshold);
      if (alertVal !== undefined) {
        const parsedAlert = Number(alertVal);
        if (!isNaN(parsedAlert) && parsedAlert >= 0) {
          lens.minStockAlert = parsedAlert;
        }
      }

      await lens.save();
      return sendSuccess(res, 200, { lens, message: 'Lens stock updated successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/lenses/stock/:id/stock — Adjust stock quantity
  async adjustLensStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const lens = await LensStock.findOne({ _id: req.params.id, shopId });
      if (!lens) {
        throw AppError.notFound('Lens stock record not found in this shop.', 'LENS_NOT_FOUND');
      }

      const { newQuantity, reason } = req.body;
      if (newQuantity === undefined || isNaN(newQuantity) || Number(newQuantity) < 0) {
        throw AppError.badRequest('Valid non-negative quantity is required.', 'INVALID_QUANTITY');
      }

      const qty = Number(newQuantity);
      const prevQty = lens.quantity;
      const diff = qty - prevQty;

      lens.quantity = qty;
      await lens.save();

      await StockLog.create({
        shopId,
        productName: lens.name,
        category: 'Lens',
        type: diff > 0 ? 'STOCK ADD' : 'ADJUSTMENT',
        quantityChanged: diff,
        previousStock: prevQty,
        newStock: qty,
        reason: reason || 'Manual Lens Stock Adjustment',
        createdBy: req.user.name || 'Staff',
      });

      return sendSuccess(res, 200, { lens, message: 'Lens stock quantity adjusted successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // DELETE /api/v1/lenses/stock/:id — Delete lens stock record (Authorized with audit log)
  async deleteLensStock(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const lens = await LensStock.findOneAndDelete({ _id: req.params.id, shopId });
      if (!lens) {
        throw AppError.notFound('Lens stock record not found in this shop.', 'LENS_NOT_FOUND');
      }

      await AuditLog.create({
        shopId,
        action: 'LENS_STOCK_DELETED',
        targetType: 'LensStock',
        targetId: lens._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: req.body?.reason || 'Lens stock record deleted from inventory',
        details: {
          name: lens.name,
          boxNumber: lens.boxNumber,
          lastQuantity: lens.quantity,
        },
      });

      await StockLog.create({
        shopId,
        productName: lens.name,
        category: 'Lens',
        type: 'ADJUSTMENT',
        quantityChanged: -lens.quantity,
        previousStock: lens.quantity,
        newStock: 0,
        reason: 'Lens stock deleted from inventory',
        createdBy: req.user.name || 'Owner',
      });

      return sendSuccess(res, 200, { message: 'Lens stock record removed from inventory.', id: lens._id });
    } catch (err) {
      next(err);
    }
  },
};
