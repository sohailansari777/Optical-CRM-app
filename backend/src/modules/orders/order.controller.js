import crypto from 'node:crypto';
import mongoose from 'mongoose';
import { Order } from './order.model.js';
import { Customer } from '../customers/customer.model.js';
import { formatPrescriptionPayload, hasPrescriptionValues } from '../customers/customer.controller.js';
import { Frame } from '../inventory/frame.model.js';
import { LensStock } from '../lenses/lens-stock.model.js';
import { LensSection } from '../lenses/lens-section.model.js';
import { StockLog } from '../inventory/stock-log.model.js';
import { Shop } from '../shops/shop.model.js';
import { AuditLog } from '../audit/audit-log.model.js';
import { AppError } from '../../utils/app-error.js';
import { sendSuccess } from '../../utils/response.js';
import { normalizePhoneNumber } from '../../utils/phone.js';

function escapeRegex(text) {
  return String(text).replace(/[-[\]{}()*+?.,\\^$|#\s]/g, '\\$&');
}

function formatLeanOrder(o) {
  const obj = { ...o, id: o._id };
  delete obj.__v;
  if (obj.prescription && !obj.prescription.rightEye) {
    const rx = obj.prescription;
    obj.prescription = {
      ...rx,
      id: rx._id,
      rightEye: {
        sph: rx.sphRight || '',
        cyl: rx.cylRight || '',
        axis: rx.axisRight || '',
        add: rx.addRight || '',
        vision: rx.visionRight || '',
        pd: rx.pd || '62',
      },
      leftEye: {
        sph: rx.sphLeft || '',
        cyl: rx.cylLeft || '',
        axis: rx.axisLeft || '',
        add: rx.addLeft || '',
        vision: rx.visionLeft || '',
        pd: rx.pd || '62',
      },
    };
  }
  return obj;
}

export const orderController = {
  // GET /api/v1/sales — List all sales/orders for authenticated shop
  async listOrders(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { search, paymentStatus, startDate, endDate, page, limit } = req.query;

      const query = { shopId };
      if (search && search.trim()) {
        const regex = new RegExp(search.trim(), 'i');
        query.$or = [{ invoiceNumber: regex }, { customerName: regex }, { customerPhone: regex }];
      }
      if (paymentStatus && paymentStatus !== 'All') {
        query.paymentStatus = paymentStatus.toLowerCase();
      }
      if (startDate || endDate) {
        query.orderDate = {};
        if (startDate) query.orderDate.$gte = new Date(startDate);
        if (endDate) query.orderDate.$lte = new Date(endDate);
      }

      const parsedLimit = limit ? Math.max(1, Math.min(20000, parseInt(limit, 10) || 100)) : null;
      const parsedPage = page ? Math.max(1, parseInt(page, 10) || 1) : 1;

      let orderQuery = Order.find(query).sort({ orderDate: -1 }).lean();
      if (parsedLimit !== null) {
        orderQuery = orderQuery.skip((parsedPage - 1) * parsedLimit).limit(parsedLimit);
      }

      const [rawOrders, totalCount] = await Promise.all([
        orderQuery,
        parsedLimit !== null ? Order.countDocuments(query) : Promise.resolve(null),
      ]);

      const orders = rawOrders.map(formatLeanOrder);
      const responseData = { orders, count: orders.length };
      if (parsedLimit !== null) {
        responseData.totalCount = totalCount;
        responseData.page = parsedPage;
        responseData.limit = parsedLimit;
      }

      return sendSuccess(res, 200, responseData);
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/sales/:id — Get order by ID
  async getOrderById(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }
      return sendSuccess(res, 200, { order });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales — Create a new sale with inventory decrement & customer stat updates
  async createOrder(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const {
        customerId: providedCustomerId,
        customerName: providedCustomerName,
        customerPhone: providedCustomerPhone = '',
        customerAddress: providedCustomerAddress,
        address: providedAddress,
        prescription,
        frameName = '',
        lensName = '',
        totalCost,
        advancePaid,
        items,
        discount = 0,
        paidAmount,
        paymentMethod = 'cash',
        deliveryDate,
        notes = '',
        invoiceNumber: customInvoice,
        idempotencyKey: providedIdempotencyKey,
      } = req.body;

      // Prevent duplicate sale submission from double-clicks or retries
      const cleanIdempotencyKey = providedIdempotencyKey ? String(providedIdempotencyKey).trim() : null;
      if (cleanIdempotencyKey) {
        const existingOrder = await Order.findOne({ shopId, idempotencyKey: cleanIdempotencyKey });
        if (existingOrder) {
          const existingCust = existingOrder.customerId ? await Customer.findOne({ _id: existingOrder.customerId, shopId }) : null;
          return sendSuccess(res, 200, {
            order: existingOrder,
            customer: existingCust,
            customerId: existingOrder.customerId,
            message: 'Sale already processed (idempotent submission).',
          });
        }
      }

      let customerId = providedCustomerId;
      let customerName = providedCustomerName ? String(providedCustomerName).trim() : '';
      const rawPhone = providedCustomerPhone !== undefined && providedCustomerPhone !== null ? String(providedCustomerPhone).trim() : '';
      const normalizedPhone = normalizePhoneNumber(rawPhone);
      let customerPhone = normalizedPhone || rawPhone;

      if (!customerName && !customerId) {
        throw AppError.badRequest('Customer Name is required.', 'CUSTOMER_REQUIRED');
      }

      const isSimpleBill = (totalCost !== undefined && totalCost !== null && String(totalCost).trim() !== '');

      if (!isSimpleBill && (!items || !Array.isArray(items) || items.length === 0)) {
        throw AppError.badRequest('Total Cost is required.', 'INVALID_TOTAL_COST');
      }

      let calculatedSubtotal = 0;
      let calculatedTax = 0;
      let netTotal = 0;
      let numDiscount = discount !== undefined && discount !== null ? Number(discount) : 0;
      let numPaid = 0;
      let remainingAmount = 0;
      let finalTotalCost = 0;
      let finalAdvancePaid = 0;
      let finalBalanceDue = 0;
      const sanitizedItems = [];

      if (isSimpleBill) {
        finalTotalCost = Number(totalCost);
        if (isNaN(finalTotalCost) || finalTotalCost <= 0) {
          throw AppError.badRequest('Total Cost must be a valid positive monetary amount.', 'INVALID_TOTAL_COST');
        }

        const rawAdvance = advancePaid !== undefined && advancePaid !== null ? advancePaid : (paidAmount !== undefined && paidAmount !== null ? paidAmount : 0);
        finalAdvancePaid = Number(rawAdvance);
        if (isNaN(finalAdvancePaid) || finalAdvancePaid < 0) {
          throw AppError.badRequest('Advance Paid cannot be negative.', 'INVALID_ADVANCE_PAID');
        }
        if (finalAdvancePaid > finalTotalCost) {
          throw AppError.badRequest('Advance Paid cannot exceed Total Cost.', 'ADVANCE_EXCEEDS_TOTAL');
        }

        finalBalanceDue = Math.round((finalTotalCost - finalAdvancePaid) * 100) / 100;
        calculatedSubtotal = finalTotalCost;
        netTotal = finalTotalCost;
        numPaid = finalAdvancePaid;
        remainingAmount = finalBalanceDue;
        calculatedTax = 0; // Do not apply automatic tax unless explicitly configured
      }

      const rawAddress = providedCustomerAddress !== undefined ? providedCustomerAddress : providedAddress;
      const cleanAddress = rawAddress !== undefined && rawAddress !== null ? String(rawAddress).trim() : null;

      let customer = null;
      if (customerId && mongoose.Types.ObjectId.isValid(customerId)) {
        customer = await Customer.findOne({ _id: customerId, shopId });
      }

      // If not found by customerId, match by normalized mobile number within the authenticated shop
      if (!customer && normalizedPhone) {
        customer = await Customer.findOne({
          shopId,
          $or: [
            { phone: normalizedPhone },
            { phone: rawPhone },
            { phone: new RegExp(normalizedPhone + '$') },
          ],
        });
      }

      if (customer) {
        if (!customerName) customerName = customer.name;
        // Update customer name if previous was generic/empty and new name is provided
        if (customerName && (!customer.name || customer.name === 'Walk-in Customer')) {
          customer.name = customerName;
        }
        // Normalize stored phone if previously not normalized
        if (normalizedPhone && customer.phone !== normalizedPhone) {
          customer.phone = normalizedPhone;
        }
        if (cleanAddress !== null && cleanAddress.length > 0) {
          customer.address = cleanAddress;
        }
        customer.isArchived = false;
        customerId = customer._id;
      } else {
        // Create new customer record linked to this shop
        customer = await Customer.create({
          shopId,
          name: customerName || 'Walk-in Customer',
          phone: customerPhone,
          address: cleanAddress || '',
          prescription: null,
          prescriptionHistory: [],
        });
        customerId = customer._id;
      }

      const shop = await Shop.findById(shopId);

      if (isSimpleBill) {
        // Build sanitizedItems
        if (items && Array.isArray(items) && items.length > 0) {
          for (const item of items) {
            let prodId = item.productId || null;
            if (!prodId && item.title) {
              if (item.category === 'Frame') {
                const f = await Frame.findOne({
                  shopId,
                  $or: [
                    { name: new RegExp('^' + escapeRegex(String(item.title).trim()) + '$', 'i') },
                    { sku: String(item.title).trim().toUpperCase() },
                  ],
                });
                if (f) prodId = f._id;
              } else if (item.category === 'Lens') {
                const l = await LensStock.findOne({
                  shopId,
                  $or: [
                    { name: new RegExp('^' + escapeRegex(String(item.title).trim()) + '$', 'i') },
                    { sku: String(item.title).trim().toUpperCase() },
                  ],
                });
                if (l) prodId = l._id;
              }
            }
            sanitizedItems.push({
              title: String(item.title || 'Item').trim(),
              category: item.category || 'General',
              price: Number(item.price || finalTotalCost),
              quantity: Number(item.quantity || 1),
              productId: prodId,
            });
          }
        } else {
          if (frameName && String(frameName).trim()) {
            const cleanFrame = String(frameName).trim();
            const matchedFrame = await Frame.findOne({
              shopId,
              $or: [
                { name: new RegExp('^' + escapeRegex(cleanFrame) + '$', 'i') },
                { sku: cleanFrame.toUpperCase() },
              ],
            });
            sanitizedItems.push({
              title: cleanFrame,
              category: 'Frame',
              price: (lensName && String(lensName).trim()) ? Math.round(finalTotalCost / 2 * 100) / 100 : finalTotalCost,
              quantity: 1,
              productId: matchedFrame ? matchedFrame._id : null,
            });
          }
          if (lensName && String(lensName).trim()) {
            const cleanLens = String(lensName).trim();
            const matchedLens = await LensStock.findOne({
              shopId,
              $or: [
                { name: new RegExp('^' + escapeRegex(cleanLens) + '$', 'i') },
                { sku: cleanLens.toUpperCase() },
              ],
            });
            sanitizedItems.push({
              title: cleanLens,
              category: 'Lens',
              price: (frameName && String(frameName).trim()) ? Math.round((finalTotalCost - Math.round(finalTotalCost / 2 * 100) / 100) * 100) / 100 : finalTotalCost,
              quantity: 1,
              productId: matchedLens ? matchedLens._id : null,
            });
          }
          if (sanitizedItems.length === 0) {
            sanitizedItems.push({
              title: 'Optical Bill',
              category: 'General',
              price: finalTotalCost,
              quantity: 1,
            });
          }
        }

        // Validate stock availability for simple bill items
        for (const it of sanitizedItems) {
          if (it.productId) {
            if (it.category === 'Frame') {
              const f = await Frame.findOne({ _id: it.productId, shopId });
              if (f && f.stockQuantity < it.quantity) {
                throw AppError.badRequest(
                  `Insufficient stock for frame "${f.name}". Available: ${f.stockQuantity}, Requested: ${it.quantity}`,
                  'INSUFFICIENT_STOCK'
                );
              }
            } else if (it.category === 'Lens') {
              const l = await LensStock.findOne({ _id: it.productId, shopId });
              if (l && l.quantity < it.quantity) {
                throw AppError.badRequest(
                  `Insufficient stock for lens "${l.name}". Available: ${l.quantity}, Requested: ${it.quantity}`,
                  'INSUFFICIENT_STOCK'
                );
              }
            }
          }
        }
      } else {
        // Itemized calculations fallback
        if (!items || !Array.isArray(items) || items.length === 0) {
          throw AppError.badRequest('Total Cost or at least one order item is required.', 'ITEMS_REQUIRED');
        }

        for (const item of items) {
          if (!item.title || !String(item.title).trim()) {
            throw AppError.badRequest('Each item must have a valid title.', 'INVALID_ITEM_TITLE');
          }

          const qty = Number(item.quantity);
          if (!Number.isInteger(qty) || qty <= 0) {
            throw AppError.badRequest(
              `Quantity for "${item.title}" must be a positive integer greater than zero.`,
              'INVALID_QUANTITY'
            );
          }

          let itemPrice = Number(item.price);
          if (isNaN(itemPrice) || itemPrice < 0) {
            throw AppError.badRequest(
              `Price for "${item.title}" cannot be negative or invalid.`,
              'INVALID_PRICE'
            );
          }

          let prodId = item.productId || null;
          if (!prodId && item.title) {
            if (item.category === 'Frame') {
              const f = await Frame.findOne({
                shopId,
                $or: [
                  { name: new RegExp('^' + escapeRegex(String(item.title).trim()) + '$', 'i') },
                  { sku: String(item.title).trim().toUpperCase() },
                ],
              });
              if (f) prodId = f._id;
            } else if (item.category === 'Lens') {
              const l = await LensStock.findOne({
                shopId,
                $or: [
                  { name: new RegExp('^' + escapeRegex(String(item.title).trim()) + '$', 'i') },
                  { sku: String(item.title).trim().toUpperCase() },
                ],
              });
              if (l) prodId = l._id;
            }
          }

          // Validate stock availability and authoritative price
          if (prodId) {
            if (item.category === 'Frame') {
              const frame = await Frame.findOne({ _id: prodId, shopId });
              if (!frame) {
                throw AppError.notFound(`Product with ID "${prodId}" not found in this shop.`, 'PRODUCT_NOT_FOUND');
              }
              if (frame.stockQuantity < qty) {
                throw AppError.badRequest(
                  `Insufficient stock for "${frame.name}". Available: ${frame.stockQuantity}, Requested: ${qty}`,
                  'INSUFFICIENT_STOCK'
                );
              }
              itemPrice = Number(frame.sellingPrice);
            } else if (item.category === 'Lens') {
              const lens = await LensStock.findOne({ _id: prodId, shopId });
              if (lens) {
                if (lens.quantity < qty) {
                  throw AppError.badRequest(
                    `Insufficient stock for "${lens.name}". Available: ${lens.quantity}, Requested: ${qty}`,
                    'INSUFFICIENT_STOCK'
                  );
                }
                itemPrice = Number(lens.sellingPrice);
              }
            }
          }

          const lineTotal = Math.round(itemPrice * qty * 100) / 100;
          calculatedSubtotal = Math.round((calculatedSubtotal + lineTotal) * 100) / 100;

          sanitizedItems.push({
            title: String(item.title).trim(),
            category: item.category || 'Frame',
            price: itemPrice,
            quantity: qty,
            productId: prodId,
          });
        }

        // Validate discount (defaults to 0, cannot exceed subtotal)
        if (isNaN(numDiscount) || numDiscount < 0) {
          throw AppError.badRequest('Discount cannot be negative.', 'INVALID_DISCOUNT');
        }
        if (numDiscount > calculatedSubtotal) {
          throw AppError.badRequest(
            `Discount (₹${numDiscount}) cannot exceed subtotal (₹${calculatedSubtotal}).`,
            'DISCOUNT_EXCEEDS_SUBTOTAL'
          );
        }

        // Calculate authoritative tax (GST) from shop configuration (default 18% GST for optical trade)
        const taxRate = (shop?.settings?.taxPercentage && Number(shop.settings.taxPercentage) > 0)
          ? Number(shop.settings.taxPercentage)
          : 18;
        const taxableAmount = Math.max(0, Math.round((calculatedSubtotal - numDiscount) * 100) / 100);
        calculatedTax = Math.round(taxableAmount * (taxRate / 100) * 100) / 100;

        // Authoritative payable net total
        netTotal = Math.round((taxableAmount + calculatedTax) * 100) / 100;

        // Validate advance / paid amount
        const rawPaid = paidAmount !== undefined && paidAmount !== null ? paidAmount : (advancePaid !== undefined && advancePaid !== null ? advancePaid : 0);
        numPaid = Number(rawPaid);
        if (isNaN(numPaid) || numPaid < 0) {
          throw AppError.badRequest('Paid amount cannot be negative.', 'INVALID_PAID_AMOUNT');
        }
        if (numPaid > netTotal) {
          throw AppError.badRequest(
            `Paid amount (₹${numPaid}) cannot exceed total payable amount (₹${netTotal}).`,
            'PAID_EXCEEDS_TOTAL'
          );
        }

        remainingAmount = Math.max(0, Math.round((netTotal - numPaid) * 100) / 100);
        finalTotalCost = netTotal;
        finalAdvancePaid = numPaid;
        finalBalanceDue = remainingAmount;
      }

      const paymentStatus = remainingAmount === 0 ? 'paid' : numPaid > 0 ? 'partial' : 'unpaid';

      // Generate invoice number or validate custom invoice uniqueness
      const customTrimmed = customInvoice ? customInvoice.trim() : '';
      let baseAutoInvoiceNumber = '';
      let invoiceNumber = customTrimmed;
      if (invoiceNumber) {
        const existingCustom = await Order.findOne({ shopId, invoiceNumber });
        if (existingCustom) {
          throw AppError.conflict(
            `Invoice number "${invoiceNumber}" already exists in this shop.`,
            'DUPLICATE_INVOICE'
          );
        }
      } else {
        const prefix = shop?.settings?.invoicePrefix || 'INV-';
        const count = await Order.countDocuments({ shopId });
        const padCount = String(count + 1).padStart(4, '0');
        const year = new Date().getFullYear();
        baseAutoInvoiceNumber = `${prefix}${year}-${padCount}`;
        invoiceNumber = baseAutoInvoiceNumber;

        // Guard against concurrency/deletion duplicates even across rapid bulk inserts
        const existingInvoice = await Order.findOne({ shopId, invoiceNumber }).select('_id').lean();
        if (existingInvoice) {
          invoiceNumber = `${baseAutoInvoiceNumber}-${crypto.randomUUID().slice(0, 6).toUpperCase()}`;
        }
      }

      // Authoritative backend creation timestamp (never overwrite with device clock)
      const orderDate = new Date();

      // Build initial payment transaction history
      const initialPayments = [];
      if (numPaid > 0) {
        initialPayments.push({
          transactionId: `TXN-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
          type: numPaid < netTotal ? 'advance' : 'payment',
          amount: numPaid,
          paymentMethod: paymentMethod.toLowerCase(),
          date: orderDate,
          notes: numPaid < netTotal ? 'Advance payment on bill creation' : 'Full payment on bill creation',
          recordedBy: req.user?.name || 'Staff',
        });
      }

      // Calculate recorded supplier/material cost for products where available
      let calculatedCostPrice = 0;
      for (const item of sanitizedItems) {
        if (item.productId) {
          const f = await Frame.findOne({ _id: item.productId, shopId });
          if (f && f.purchasePrice && Number(f.purchasePrice) > 0) {
            calculatedCostPrice = Math.round((calculatedCostPrice + Number(f.purchasePrice) * item.quantity) * 100) / 100;
          }
        }
      }

      // Format prescription if provided with actual values, otherwise inherit customer's current prescription
      let orderRx = null;
      const rxHasValues = hasPrescriptionValues(prescription);
      if (rxHasValues) {
        orderRx = formatPrescriptionPayload(prescription, {
          orderInvoiceNumber: invoiceNumber,
          date: orderDate,
        });
      } else if (customer.prescription) {
        orderRx = customer.prescription;
      }

      // Create Order in MongoDB (retry auto-generated invoiceNumber if a concurrent sale claimed the sequence slot)
      let order;
      const maxCreateAttempts = customTrimmed ? 1 : 5;
      for (let attempt = 0; attempt < maxCreateAttempts; attempt += 1) {
        try {
          order = await Order.create({
            shopId,
            invoiceNumber,
            customerId: customer._id,
            customerName: customerName || customer.name,
            customerPhone: customerPhone || customer.phone || '',
            customerAddress: customer.address || cleanAddress || '',
            customerEmail: customer.email || '',
            frameName: frameName ? String(frameName).trim() : '',
            lensName: lensName ? String(lensName).trim() : '',
            totalCost: finalTotalCost,
            advancePaid: finalAdvancePaid,
            balanceDue: finalBalanceDue,
            prescription: orderRx,
            items: sanitizedItems,
            subtotal: calculatedSubtotal,
            discount: numDiscount,
            tax: calculatedTax,
            total: netTotal,
            paidAmount: numPaid,
            remainingAmount,
            costPrice: calculatedCostPrice,
            payments: initialPayments,
            paymentStatus,
            paymentMethod: paymentMethod.toLowerCase(),
            orderDate,
            deliveryDate: deliveryDate ? new Date(deliveryDate) : null,
            status: 'confirmed',
            notes: notes ? notes.trim() : '',
            idempotencyKey: cleanIdempotencyKey,
          });
          break;
        } catch (createErr) {
          const isInvoiceDup =
            createErr?.code === 11000 &&
            (createErr?.keyPattern?.invoiceNumber || createErr?.message?.includes('invoiceNumber'));
          if (!customTrimmed && isInvoiceDup && attempt < maxCreateAttempts - 1) {
            invoiceNumber = `${baseAutoInvoiceNumber}-${crypto.randomUUID().slice(0, 6).toUpperCase()}`;
            continue;
          }
          throw createErr;
        }
      }

      // Decrement stock for frames and lenses atomically and log movements
      let inventoryDeducted = false;
      for (const item of sanitizedItems) {
        if (item.productId) {
          if (item.category === 'Frame') {
            const updatedFrame = await Frame.findOneAndUpdate(
              { _id: item.productId, shopId, stockQuantity: { $gte: item.quantity } },
              { $inc: { stockQuantity: -item.quantity } },
              { new: true }
            );
            if (updatedFrame) {
              inventoryDeducted = true;
              await StockLog.create({
                shopId,
                productName: updatedFrame.name,
                category: 'Frame',
                type: 'SALE DEDUCTION',
                quantityChanged: -item.quantity,
                previousStock: updatedFrame.stockQuantity + item.quantity,
                newStock: updatedFrame.stockQuantity,
                reason: `Sale ${invoiceNumber}`,
                createdBy: req.user.name || 'Staff',
              });
            }
          } else if (item.category === 'Lens') {
            const updatedLens = await LensStock.findOneAndUpdate(
              { _id: item.productId, shopId, quantity: { $gte: item.quantity } },
              { $inc: { quantity: -item.quantity } },
              { new: true }
            );
            if (updatedLens) {
              inventoryDeducted = true;
              await StockLog.create({
                shopId,
                productName: updatedLens.name,
                category: 'Lens',
                type: 'SALE DEDUCTION',
                quantityChanged: -item.quantity,
                previousStock: updatedLens.quantity + item.quantity,
                newStock: updatedLens.quantity,
                reason: `Sale ${invoiceNumber}`,
                createdBy: req.user.name || 'Staff',
              });

              // Also sync row cell in LensSection if linked
              if (updatedLens.sectionId && updatedLens.rowId) {
                const sec = await LensSection.findOne({ _id: updatedLens.sectionId, shopId });
                if (sec) {
                  const stockCol = sec.columns.find((c) => c.type === 'stock' || c.name.toLowerCase().includes('stock'))?.columnId;
                  if (stockCol) {
                    for (const r of sec.rows) {
                      if (r.rowId === updatedLens.rowId) {
                        if (r.cells instanceof Map) {
                          r.cells.set(stockCol, String(updatedLens.quantity));
                        } else if (r.cells) {
                          r.cells[stockCol] = String(updatedLens.quantity);
                        }
                      }
                    }
                    await sec.save();
                  }
                }
              }
            }
          }
        }
      }

      order.inventoryDeducted = inventoryDeducted;

      // Link order ID and invoice number to order's prescription and customer's prescription
      if (orderRx) {
        orderRx.orderId = order._id;
        orderRx.orderInvoiceNumber = invoiceNumber;
        order.prescription = orderRx;
      }
      await order.save();

      // If prescription was explicitly provided in sale with values, update customer record and preserve history
      if (rxHasValues) {
        if (customer.prescription) {
          customer.prescriptionHistory.unshift(customer.prescription);
        }
        customer.prescription = orderRx;
      }

      // Update customer total metrics and persist customer to MongoDB
      customer.totalSpent = Math.round(((customer.totalSpent || 0) + netTotal) * 100) / 100;
      customer.totalOrdersCount = (customer.totalOrdersCount || 0) + 1;
      customer.lastOrderDate = orderDate;
      await customer.save();

      // Record immutable audit log
      await AuditLog.create({
        shopId,
        action: 'ORDER_CREATED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Staff',
        userRole: req.user.role || 'staff',
        reason: 'New bill created',
        details: {
          invoiceNumber: order.invoiceNumber,
          total: order.total,
          advancePaid: finalAdvancePaid,
          balanceDue: finalBalanceDue,
        },
      });

      return sendSuccess(res, 201, {
        order,
        customer,
        customerId: customer._id,
        message: 'Sale completed and invoice generated.',
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales/:id/payments — Record subsequent payment against balance due
  async recordPayment(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      if (order.status === 'cancelled') {
        throw AppError.badRequest('Cannot record payment on a cancelled order.', 'ORDER_CANCELLED');
      }

      if (order.remainingAmount <= 0) {
        throw AppError.badRequest('Order is already fully paid. Outstanding balance is ₹0.', 'ORDER_ALREADY_PAID');
      }

      const { amount, paymentMethod = 'cash', notes = '', idempotencyKey } = req.body;
      const numAmount = Number(amount);
      if (isNaN(numAmount) || numAmount <= 0) {
        throw AppError.badRequest('Payment amount must be a positive number.', 'INVALID_PAYMENT_AMOUNT');
      }

      const roundedAmount = Math.round(numAmount * 100) / 100;
      if (roundedAmount > order.remainingAmount) {
        throw AppError.badRequest(
          `Payment amount (₹${roundedAmount}) cannot exceed outstanding balance (₹${order.remainingAmount}).`,
          'AMOUNT_EXCEEDS_BALANCE'
        );
      }

      // Check for duplicate payment via idempotency key
      if (idempotencyKey && idempotencyKey.trim()) {
        const cleanKey = idempotencyKey.trim();
        const existingTxn = order.payments.find((p) => p.idempotencyKey === cleanKey);
        if (existingTxn) {
          return sendSuccess(res, 200, {
            order,
            message: 'Payment previously processed (idempotent replay).',
            transaction: existingTxn,
          });
        }
      }

      const transactionId = `TXN-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const paymentTxn = {
        transactionId,
        type: 'payment',
        amount: roundedAmount,
        paymentMethod: paymentMethod.toLowerCase(),
        date: new Date(),
        notes: notes ? String(notes).trim() : 'Balance payment received',
        recordedBy: req.user.name || 'Staff',
        userId: req.user.id || req.user._id,
        idempotencyKey: idempotencyKey ? idempotencyKey.trim() : null,
      };

      order.payments.push(paymentTxn);

      // Recalculate totals
      const authoritativeTotal = order.total > 0 ? order.total : order.totalCost;
      order.paidAmount = Math.round((order.paidAmount + roundedAmount) * 100) / 100;
      order.remainingAmount = Math.max(0, Math.round((authoritativeTotal - order.paidAmount) * 100) / 100);
      order.balanceDue = order.remainingAmount;
      order.paymentStatus = order.remainingAmount === 0 ? 'paid' : 'partial';

      await order.save();

      // Record audit log
      await AuditLog.create({
        shopId,
        action: 'PAYMENT_RECORDED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Staff',
        userRole: req.user.role || 'staff',
        reason: notes || 'Balance payment collected',
        details: {
          transactionId,
          amount: roundedAmount,
          newPaidAmount: order.paidAmount,
          remainingAmount: order.remainingAmount,
          paymentStatus: order.paymentStatus,
        },
      });

      return sendSuccess(res, 200, {
        order,
        message: 'Payment recorded successfully.',
        transaction: paymentTxn,
      });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/sales/:id/delivery — Update product delivery & handover status
  async updateDeliveryStatus(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      if (order.status === 'cancelled') {
        throw AppError.badRequest('Cannot update delivery status of a cancelled order.', 'ORDER_CANCELLED');
      }

      const { deliveryStatus, notes = '' } = req.body;
      const validDeliveryStatuses = ['pending', 'in_lab', 'ready_for_pickup', 'delivered', 'returned'];
      if (!deliveryStatus || !validDeliveryStatuses.includes(deliveryStatus)) {
        throw AppError.badRequest(`Invalid delivery status. Must be one of: ${validDeliveryStatuses.join(', ')}`, 'INVALID_DELIVERY_STATUS');
      }

      const prevStatus = order.deliveryStatus || 'pending';
      order.deliveryStatus = deliveryStatus;

      if (deliveryStatus === 'delivered') {
        order.status = 'delivered';
        order.deliveryDate = new Date();
      } else if (deliveryStatus === 'ready_for_pickup') {
        order.status = 'ready_for_pickup';
      } else if (deliveryStatus === 'in_lab') {
        order.status = 'in_lab';
      }

      const eventId = `EVT-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      order.payments.push({
        transactionId: eventId,
        type: 'delivery',
        amount: 0,
        date: new Date(),
        notes: `Delivery status updated from "${prevStatus}" to "${deliveryStatus}". ${notes}`.trim(),
        recordedBy: req.user.name || 'Staff',
        userId: req.user.id || req.user._id,
      });

      await order.save();

      await AuditLog.create({
        shopId,
        action: 'ORDER_DELIVERY_UPDATED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Staff',
        userRole: req.user.role || 'staff',
        reason: notes || 'Delivery status update',
        details: {
          previousStatus: prevStatus,
          newStatus: deliveryStatus,
          orderStatus: order.status,
        },
      });

      return sendSuccess(res, 200, {
        order,
        message: `Delivery status updated to "${deliveryStatus}".`,
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales/:id/cancel — Cancel order with refund & actual loss calculation (Owner Authorized)
  async cancelOrder(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      if (order.status === 'cancelled') {
        throw AppError.badRequest('Order is already cancelled.', 'ALREADY_CANCELLED');
      }

      const {
        reason,
        refundAmount = 0,
        refundMethod,
        refundPending = false,
        action = '',
        nonRefundableCharge = 0,
        incurredCost = 0,
        recoveries = 0,
        restockInventory = false,
        lossCategory = 'Cancellation Expense',
        lossDescription = '',
        lossReference = '',
        idempotencyKey,
      } = req.body;

      if (!reason || !String(reason).trim()) {
        throw AppError.badRequest('Cancellation reason is required.', 'REASON_REQUIRED');
      }

      const numRefund = Number(refundAmount);
      if (isNaN(numRefund) || numRefund < 0) {
        throw AppError.badRequest('Refund amount cannot be negative.', 'INVALID_REFUND_AMOUNT');
      }

      const maxRefundable = Math.max(0, Math.round((order.paidAmount - (order.refundedAmount || 0)) * 100) / 100);
      const roundedRefund = Math.round(numRefund * 100) / 100;
      if (roundedRefund > maxRefundable) {
        throw AppError.badRequest(
          `Refund amount (₹${roundedRefund}) cannot exceed collected refundable amount (₹${maxRefundable}).`,
          'REFUND_EXCEEDS_COLLECTED'
        );
      }

      const isPendingRefund = Boolean(refundPending) || action === 'pending';
      const numIncurred = Math.max(0, Number(incurredCost) || 0);
      const numRecoveries = Math.max(0, Number(recoveries) || 0);
      const numNonRefundableCharge = Math.max(0, Number(nonRefundableCharge) || 0);

      // Explicit Actual Loss formula:
      // Actual Loss = Non-recoverable product/material costs + cancellation expenses - recoveries
      // Note: Refunded advances are returned cash, NOT business losses.
      const actualLoss = Math.max(0, Math.round((numIncurred - numRecoveries) * 100) / 100);

      // If incurred cost specified, record into losses array as approved loss
      if (numIncurred > 0) {
        const lossId = `LOSS-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
        order.losses.push({
          lossId,
          category: lossCategory || 'Cancellation Expense',
          amount: numIncurred,
          description: lossDescription || reason.trim(),
          reference: lossReference || '',
          recordedBy: req.user.name || 'Owner',
          recordedAt: new Date(),
          approvalStatus: 'approved',
          approvedBy: req.user.name || 'Owner',
          approvedAt: new Date(),
          isReversed: false,
        });

        order.payments.push({
          transactionId: lossId,
          type: 'loss',
          amount: actualLoss,
          date: new Date(),
          notes: `Cancellation expense incurred: ₹${actualLoss}`,
          recordedBy: req.user.name || 'Owner',
          userId: req.user.id || req.user._id,
        });
      }

      // Handle refund: immediate refund vs refund pending
      if (isPendingRefund) {
        const pendingAmount = roundedRefund > 0 ? roundedRefund : maxRefundable;
        order.pendingRefundAmount = pendingAmount;
        order.paymentStatus = 'refund_pending';

        order.payments.push({
          transactionId: `CAN-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
          type: 'cancellation',
          amount: pendingAmount,
          paymentMethod: (refundMethod || order.paymentMethod || 'cash').toLowerCase(),
          date: new Date(),
          notes: `Order Cancelled. Reason: ${reason.trim()} (Pending Refund: ₹${pendingAmount})`,
          recordedBy: req.user.name || 'Owner',
          userId: req.user.id || req.user._id,
        });
      } else if (roundedRefund > 0) {
        const refundTxnId = `REF-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
        order.payments.push({
          transactionId: refundTxnId,
          type: 'refund',
          amount: roundedRefund,
          paymentMethod: (refundMethod || order.paymentMethod || 'cash').toLowerCase(),
          date: new Date(),
          notes: `Cancellation Refund: ${reason.trim()}`,
          recordedBy: req.user.name || 'Owner',
          userId: req.user.id || req.user._id,
          idempotencyKey: idempotencyKey ? idempotencyKey.trim() : null,
        });
        order.refundedAmount = Math.round(((order.refundedAmount || 0) + roundedRefund) * 100) / 100;
        order.pendingRefundAmount = 0;

        if (order.refundedAmount >= order.paidAmount && order.paidAmount > 0) {
          order.paymentStatus = 'refunded';
        } else {
          order.paymentStatus = 'partially_refunded';
        }
      } else {
        order.payments.push({
          transactionId: `CAN-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
          type: 'cancellation',
          amount: 0,
          date: new Date(),
          notes: `Order Cancelled. Reason: ${reason.trim()}${numNonRefundableCharge > 0 ? ` (Retained: ₹${numNonRefundableCharge})` : ''}`,
          recordedBy: req.user.name || 'Owner',
          userId: req.user.id || req.user._id,
        });
      }

      // Mark order as cancelled and clear active remaining balance
      order.status = 'cancelled';
      order.deliveryStatus = 'cancelled';
      order.remainingAmount = 0;
      order.balanceDue = 0;

      order.cancellation = {
        cancelledAt: new Date(),
        cancelledBy: req.user.name || 'Owner',
        reason: reason.trim(),
        refundAmount: isPendingRefund ? 0 : roundedRefund,
        pendingRefundAmount: isPendingRefund ? (roundedRefund > 0 ? roundedRefund : maxRefundable) : 0,
        isRefundPending: isPendingRefund,
        nonRefundableCharge: numNonRefundableCharge,
        incurredCost: numIncurred,
        recoveries: numRecoveries,
        actualLoss,
        restocked: Boolean(restockInventory),
      };

      // Restore inventory only if product was actually returned to sellable stock and previously deducted
      if (restockInventory && order.inventoryDeducted !== false) {
        for (const item of order.items) {
          if (item.productId) {
            // Restore frame stock
            const frame = await Frame.findOne({ _id: item.productId, shopId });
            if (frame) {
              const prevStock = frame.stockQuantity;
              frame.stockQuantity += item.quantity;
              await frame.save();

              await StockLog.create({
                shopId,
                productName: frame.name,
                category: 'Frame',
                type: 'SALE RETURN',
                quantityChanged: item.quantity,
                previousStock: prevStock,
                newStock: frame.stockQuantity,
                reason: `Cancelled Order ${order.invoiceNumber} Restock`,
                createdBy: req.user.name || 'Owner',
              });
            }

            // Restore lens stock
            const lens = await LensStock.findOne({ _id: item.productId, shopId });
            if (lens) {
              const prevStock = lens.quantity;
              lens.quantity += item.quantity;
              await lens.save();

              await StockLog.create({
                shopId,
                productName: lens.name,
                category: 'Lens',
                type: 'SALE RETURN',
                quantityChanged: item.quantity,
                previousStock: prevStock,
                newStock: lens.quantity,
                reason: `Cancelled Order ${order.invoiceNumber} Restock`,
                createdBy: req.user.name || 'Owner',
              });

              if (lens.sectionId && lens.rowId) {
                const sec = await LensSection.findOne({ _id: lens.sectionId, shopId });
                if (sec) {
                  const stockCol = sec.columns.find((c) => c.type === 'stock' || c.name.toLowerCase().includes('stock'))?.columnId;
                  if (stockCol) {
                    for (const r of sec.rows) {
                      if (r.rowId === lens.rowId) {
                        if (r.cells instanceof Map) {
                          r.cells.set(stockCol, String(lens.quantity));
                        } else if (r.cells) {
                          r.cells[stockCol] = String(lens.quantity);
                        }
                      }
                    }
                    await sec.save();
                  }
                }
              }
            }
          }
        }
        order.inventoryDeducted = false;
      }

      // Adjust customer total metrics so cancelled order does not inflate stats
      if (order.customerId) {
        const customer = await Customer.findOne({ _id: order.customerId, shopId });
        if (customer) {
          customer.totalSpent = Math.max(0, Math.round(((customer.totalSpent || 0) - order.total) * 100) / 100);
          customer.totalOrdersCount = Math.max(0, (customer.totalOrdersCount || 1) - 1);
          await customer.save();
        }
      }

      await order.save();

      // Record immutable audit log
      await AuditLog.create({
        shopId,
        action: 'ORDER_CANCELLED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: reason.trim(),
        details: {
          invoiceNumber: order.invoiceNumber,
          refundAmount: isPendingRefund ? 0 : roundedRefund,
          pendingRefundAmount: order.pendingRefundAmount,
          isRefundPending: isPendingRefund,
          actualLoss,
          incurredCost: numIncurred,
          recoveries: numRecoveries,
          restocked: Boolean(restockInventory),
        },
      });

      return sendSuccess(res, 200, {
        order,
        message: 'Order cancelled successfully and financial settlement recorded.',
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales/:id/refunds — Issue partial or full refund on an order (Owner Authorized)
  async issueRefund(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      const { amount, reason = '', paymentMethod, idempotencyKey } = req.body;
      const numAmount = Number(amount);
      if (isNaN(numAmount) || numAmount <= 0) {
        throw AppError.badRequest('Refund amount must be a positive number.', 'INVALID_REFUND_AMOUNT');
      }

      const roundedRefund = Math.round(numAmount * 100) / 100;
      const maxRefundable = Math.max(0, Math.round((order.paidAmount - (order.refundedAmount || 0)) * 100) / 100);

      if (roundedRefund > maxRefundable) {
        throw AppError.badRequest(
          `Refund amount (₹${roundedRefund}) cannot exceed eligible refundable amount (₹${maxRefundable}).`,
          'REFUND_EXCEEDS_COLLECTED'
        );
      }

      // Check idempotency
      if (idempotencyKey && idempotencyKey.trim()) {
        const cleanKey = idempotencyKey.trim();
        const existingTxn = order.payments.find((p) => p.idempotencyKey === cleanKey);
        if (existingTxn) {
          return sendSuccess(res, 200, {
            order,
            message: 'Refund previously processed (idempotent replay).',
            transaction: existingTxn,
          });
        }
      }

      const refundTxnId = `REF-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const refundTxn = {
        transactionId: refundTxnId,
        type: 'refund',
        amount: roundedRefund,
        paymentMethod: (paymentMethod || order.paymentMethod || 'cash').toLowerCase(),
        date: new Date(),
        notes: reason ? String(reason).trim() : 'Customer refund issued',
        recordedBy: req.user.name || 'Owner',
        userId: req.user.id || req.user._id,
        idempotencyKey: idempotencyKey ? idempotencyKey.trim() : null,
      };

      order.payments.push(refundTxn);
      order.refundedAmount = Math.round(((order.refundedAmount || 0) + roundedRefund) * 100) / 100;

      // Decrement pendingRefundAmount if any
      if (order.pendingRefundAmount > 0) {
        order.pendingRefundAmount = Math.max(0, Math.round((order.pendingRefundAmount - roundedRefund) * 100) / 100);
        if (order.cancellation) {
          order.cancellation.pendingRefundAmount = order.pendingRefundAmount;
          order.cancellation.isRefundPending = order.pendingRefundAmount > 0;
          order.cancellation.refundAmount = Math.round(((order.cancellation.refundAmount || 0) + roundedRefund) * 100) / 100;
        }
      }

      if (order.refundedAmount >= order.paidAmount && order.paidAmount > 0) {
        order.paymentStatus = 'refunded';
      } else if (order.refundedAmount > 0) {
        order.paymentStatus = 'partially_refunded';
      }

      await order.save();

      await AuditLog.create({
        shopId,
        action: 'REFUND_ISSUED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: reason || 'Customer refund',
        details: {
          transactionId: refundTxnId,
          amount: roundedRefund,
          totalRefunded: order.refundedAmount,
        },
      });

      return sendSuccess(res, 200, {
        order,
        message: 'Refund processed successfully.',
        transaction: refundTxn,
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales/:id/losses — Record cancellation cost / loss record (Owner Authorized)
  async recordLoss(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      const { category, amount, description, reference = '', approvalStatus = 'approved', recoveries = 0 } = req.body;
      const numAmount = Number(amount);
      if (isNaN(numAmount) || numAmount <= 0) {
        throw AppError.badRequest('Loss amount must be a positive number.', 'INVALID_LOSS_AMOUNT');
      }
      if (!description || !String(description).trim()) {
        throw AppError.badRequest('Description or reason for loss is required.', 'DESCRIPTION_REQUIRED');
      }

      const lossId = `LOSS-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const numRecoveries = Math.max(0, Number(recoveries) || 0);

      const newLoss = {
        lossId,
        category: category ? String(category).trim() : 'Cancellation Expense',
        amount: Math.round(numAmount * 100) / 100,
        description: String(description).trim(),
        reference: String(reference).trim(),
        recordedBy: req.user.name || 'Owner',
        recordedAt: new Date(),
        approvalStatus: approvalStatus === 'pending_approval' ? 'pending_approval' : 'approved',
        approvedBy: approvalStatus !== 'pending_approval' ? (req.user.name || 'Owner') : '',
        approvedAt: approvalStatus !== 'pending_approval' ? new Date() : null,
        isReversed: false,
      };

      order.losses.push(newLoss);

      // Recalculate actualLoss from approved non-reversed losses minus recoveries
      const totalApprovedLoss = order.losses
        .filter((l) => l.approvalStatus === 'approved' && !l.isReversed)
        .reduce((sum, l) => sum + l.amount, 0);

      const netLoss = Math.max(0, Math.round((totalApprovedLoss - (order.cancellation?.recoveries || numRecoveries)) * 100) / 100);

      if (!order.cancellation) order.cancellation = {};
      order.cancellation.incurredCost = totalApprovedLoss;
      if (numRecoveries > 0) order.cancellation.recoveries = numRecoveries;
      order.cancellation.actualLoss = netLoss;

      // Add to transaction history
      order.payments.push({
        transactionId: lossId,
        type: 'loss',
        amount: newLoss.amount,
        date: new Date(),
        notes: `Loss recorded: [${newLoss.category}] ${newLoss.description} (${newLoss.approvalStatus})`,
        recordedBy: req.user.name || 'Owner',
        userId: req.user.id || req.user._id,
      });

      await order.save();

      await AuditLog.create({
        shopId,
        action: 'LOSS_RECORDED',
        targetType: 'Order',
        targetId: order._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: description,
        details: {
          lossId,
          amount: newLoss.amount,
          category: newLoss.category,
          approvalStatus: newLoss.approvalStatus,
          actualLoss: netLoss,
        },
      });

      return sendSuccess(res, 201, {
        order,
        loss: newLoss,
        message: 'Loss record added successfully.',
      });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/sales/:id/losses/:lossId/approval — Approve or reject loss record (Owner Authorized)
  async approveLoss(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      const { status } = req.body;
      if (!['approved', 'rejected'].includes(status)) {
        throw AppError.badRequest('Status must be "approved" or "rejected".', 'INVALID_STATUS');
      }

      const loss = order.losses.find((l) => l.lossId === req.params.lossId || (l._id && l._id.toString() === req.params.lossId));
      if (!loss) {
        throw AppError.notFound('Loss record not found on this order.', 'LOSS_NOT_FOUND');
      }

      loss.approvalStatus = status;
      if (status === 'approved') {
        loss.approvedBy = req.user.name || 'Owner';
        loss.approvedAt = new Date();
      }

      // Recalculate net loss
      const totalApprovedLoss = order.losses
        .filter((l) => l.approvalStatus === 'approved' && !l.isReversed)
        .reduce((sum, l) => sum + l.amount, 0);

      const netLoss = Math.max(0, Math.round((totalApprovedLoss - (order.cancellation?.recoveries || 0)) * 100) / 100);
      if (!order.cancellation) order.cancellation = {};
      order.cancellation.incurredCost = totalApprovedLoss;
      order.cancellation.actualLoss = netLoss;

      await order.save();

      return sendSuccess(res, 200, {
        order,
        loss,
        message: `Loss record ${status}.`,
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/sales/:id/losses/:lossId/reverse — Auditable reversal/adjustment of a loss (Owner Authorized)
  async reverseLoss(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOne({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }

      const { reversalReason } = req.body;
      if (!reversalReason || !String(reversalReason).trim()) {
        throw AppError.badRequest('Reversal reason is required.', 'REASON_REQUIRED');
      }

      const loss = order.losses.find((l) => l.lossId === req.params.lossId || (l._id && l._id.toString() === req.params.lossId));
      if (!loss) {
        throw AppError.notFound('Loss record not found on this order.', 'LOSS_NOT_FOUND');
      }

      if (loss.isReversed) {
        throw AppError.badRequest('This loss record has already been reversed.', 'ALREADY_REVERSED');
      }

      loss.isReversed = true;
      loss.reversalReason = String(reversalReason).trim();
      loss.reversedBy = req.user.name || 'Owner';
      loss.reversedAt = new Date();

      // Recalculate net loss
      const totalApprovedLoss = order.losses
        .filter((l) => l.approvalStatus === 'approved' && !l.isReversed)
        .reduce((sum, l) => sum + l.amount, 0);

      const netLoss = Math.max(0, Math.round((totalApprovedLoss - (order.cancellation?.recoveries || 0)) * 100) / 100);
      if (!order.cancellation) order.cancellation = {};
      order.cancellation.incurredCost = totalApprovedLoss;
      order.cancellation.actualLoss = netLoss;

      order.payments.push({
        transactionId: `REV-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
        type: 'refund_reversal',
        amount: loss.amount,
        date: new Date(),
        notes: `Loss reversal: ${reversalReason.trim()}`,
        recordedBy: req.user.name || 'Owner',
        userId: req.user.id || req.user._id,
      });

      await order.save();

      return sendSuccess(res, 200, {
        order,
        loss,
        message: 'Loss record reversed successfully.',
      });
    } catch (err) {
      next(err);
    }
  },

  // GET /api/v1/sales/reports/cancellation-loss — Cancellation loss report with real recorded costs
  async getCancellationLossReport(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const cancelledOrders = await Order.find({ shopId, status: 'cancelled' }).sort({
        'cancellation.cancelledAt': -1,
      });

      let totalIncurredCost = 0;
      let totalRecoveries = 0;
      let totalActualLoss = 0;
      let totalRefundsIssued = 0;
      let totalRefundsPending = 0;
      let hasAnyCostData = false;

      const items = cancelledOrders.map((o) => {
        const c = o.cancellation || {};
        const incurred = Number(c.incurredCost) || 0;
        const recoveries = Number(c.recoveries) || 0;
        const loss = Number(c.actualLoss) || 0;
        const refund = Number(c.refundAmount) || 0;
        const pendingRefund = Number(o.pendingRefundAmount || c.pendingRefundAmount || 0);

        if (incurred > 0 || recoveries > 0) {
          hasAnyCostData = true;
        }

        totalIncurredCost = Math.round((totalIncurredCost + incurred) * 100) / 100;
        totalRecoveries = Math.round((totalRecoveries + recoveries) * 100) / 100;
        totalActualLoss = Math.round((totalActualLoss + loss) * 100) / 100;
        totalRefundsIssued = Math.round((totalRefundsIssued + refund) * 100) / 100;
        totalRefundsPending = Math.round((totalRefundsPending + pendingRefund) * 100) / 100;

        return {
          orderId: o._id,
          invoiceNumber: o.invoiceNumber,
          customerName: o.customerName,
          orderTotal: o.total,
          paidAmount: o.paidAmount,
          orderDate: o.orderDate,
          cancelledAt: c.cancelledAt || o.updatedAt,
          cancelledBy: c.cancelledBy || 'Owner',
          reason: c.reason || 'Not specified',
          refundAmount: refund,
          pendingRefundAmount: pendingRefund,
          isRefundPending: Boolean(c.isRefundPending || pendingRefund > 0),
          nonRefundableCharge: Number(c.nonRefundableCharge) || 0,
          incurredCost: incurred,
          recoveries,
          actualLoss: loss,
          costDataAvailable: incurred > 0 || recoveries > 0,
          restocked: Boolean(c.restocked),
          losses: o.losses || [],
        };
      });

      return sendSuccess(res, 200, {
        report: {
          cancelledOrdersCount: cancelledOrders.length,
          totalIncurredCost,
          totalRecoveries,
          totalActualLoss,
          totalRefundsIssued,
          totalRefundsPending,
          costDataUnavailable: !hasAnyCostData,
          items,
        },
      });
    } catch (err) {
      next(err);
    }
  },

  // DELETE /api/v1/sales/:id — Delete sale (e.g. for testing cleanup)
  async deleteOrder(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const order = await Order.findOneAndDelete({ _id: req.params.id, shopId });
      if (!order) {
        throw AppError.notFound('Order not found in this shop.', 'ORDER_NOT_FOUND');
      }
      return sendSuccess(res, 200, { message: 'Order deleted successfully.', id: order._id });
    } catch (err) {
      next(err);
    }
  },
};

