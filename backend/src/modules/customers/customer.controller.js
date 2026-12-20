import mongoose from 'mongoose';
import { Customer } from './customer.model.js';
import { Order } from '../orders/order.model.js';
import { AuditLog } from '../audit/audit-log.model.js';
import { AppError } from '../../utils/app-error.js';
import { sendSuccess } from '../../utils/response.js';
import { normalizePhoneNumber } from '../../utils/phone.js';

function formatLeanPrescription(rx) {
  if (!rx || typeof rx !== 'object') return null;
  return {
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

function formatLeanCustomer(c, outstandingBalance = 0) {
  const formatted = {
    ...c,
    id: c._id,
    outstandingBalance,
  };
  delete formatted.__v;
  if (formatted.prescription) {
    formatted.prescription = formatLeanPrescription(formatted.prescription);
  }
  if (Array.isArray(formatted.prescriptionHistory) && formatted.prescriptionHistory.length > 0) {
    formatted.prescriptionHistory = formatted.prescriptionHistory.map(formatLeanPrescription);
  }
  return formatted;
}

export function hasPrescriptionValues(rx) {
  if (!rx || typeof rx !== 'object') return false;
  const fields = [
    rx.sphRight, rx.cylRight, rx.axisRight, rx.addRight, rx.visionRight,
    rx.sphLeft, rx.cylLeft, rx.axisLeft, rx.addLeft, rx.visionLeft,
    rx.rightEye?.sph, rx.rightEye?.cyl, rx.rightEye?.axis, rx.rightEye?.add, rx.rightEye?.vision,
    rx.leftEye?.sph, rx.leftEye?.cyl, rx.leftEye?.axis, rx.leftEye?.add, rx.leftEye?.vision,
  ];
  return fields.some((f) => f !== undefined && f !== null && String(f).trim() !== '');
}

export function validateAxisValue(val, eyeName = 'Eye') {
  if (val === undefined || val === null) return true;
  const str = String(val).trim();
  if (str === '' || str === '—') return true;
  const num = Number(str.replace(/°/g, ''));
  if (isNaN(num) || num < 0 || num > 180) {
    throw AppError.badRequest(`Invalid ${eyeName} Axis: "${val}". Axis must be a numeric value between 0° and 180°.`, 'INVALID_AXIS');
  }
  return true;
}

export function formatPrescriptionPayload(rx, defaults = {}) {
  if (!rx || typeof rx !== 'object') return null;
  const axisRight = rx.axisRight !== undefined ? String(rx.axisRight).trim() : (rx.rightEye?.axis !== undefined ? String(rx.rightEye.axis).trim() : '');
  const axisLeft = rx.axisLeft !== undefined ? String(rx.axisLeft).trim() : (rx.leftEye?.axis !== undefined ? String(rx.leftEye.axis).trim() : '');
  validateAxisValue(axisRight, 'Right Eye');
  validateAxisValue(axisLeft, 'Left Eye');

  return {
    sphRight: rx.sphRight !== undefined ? String(rx.sphRight).trim() : (rx.rightEye?.sph !== undefined ? String(rx.rightEye.sph).trim() : ''),
    cylRight: rx.cylRight !== undefined ? String(rx.cylRight).trim() : (rx.rightEye?.cyl !== undefined ? String(rx.rightEye.cyl).trim() : ''),
    axisRight: axisRight.replace(/°/g, ''),
    addRight: rx.addRight !== undefined ? String(rx.addRight).trim() : (rx.rightEye?.add !== undefined ? String(rx.rightEye.add).trim() : ''),
    visionRight: rx.visionRight !== undefined ? String(rx.visionRight).trim() : (rx.rightEye?.vision !== undefined ? String(rx.rightEye.vision).trim() : ''),
    sphLeft: rx.sphLeft !== undefined ? String(rx.sphLeft).trim() : (rx.leftEye?.sph !== undefined ? String(rx.leftEye.sph).trim() : ''),
    cylLeft: rx.cylLeft !== undefined ? String(rx.cylLeft).trim() : (rx.leftEye?.cyl !== undefined ? String(rx.leftEye.cyl).trim() : ''),
    axisLeft: axisLeft.replace(/°/g, ''),
    addLeft: rx.addLeft !== undefined ? String(rx.addLeft).trim() : (rx.leftEye?.add !== undefined ? String(rx.leftEye.add).trim() : ''),
    visionLeft: rx.visionLeft !== undefined ? String(rx.visionLeft).trim() : (rx.leftEye?.vision !== undefined ? String(rx.leftEye.vision).trim() : ''),
    pd: rx.pd !== undefined ? String(rx.pd).trim() : (rx.rightEye?.pd || rx.leftEye?.pd || '62'),
    doctorName: rx.doctorName !== undefined ? String(rx.doctorName).trim() : '',
    orderId: rx.orderId || defaults.orderId || null,
    orderInvoiceNumber: rx.orderInvoiceNumber !== undefined ? String(rx.orderInvoiceNumber).trim() : (defaults.orderInvoiceNumber || ''),
    notes: rx.notes !== undefined ? String(rx.notes).trim() : '',
    date: rx.date ? new Date(rx.date) : (defaults.date || new Date()),
  };
}

export const customerController = {
  // GET /api/v1/customers — List all customers for authenticated shop with search, filters & authoritative balance
  async listCustomers(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { search, archived, includeArchived, startDate, endDate, orderStatus, page, limit } = req.query;

      const query = { shopId };

      if (archived === 'true') {
        query.isArchived = true;
      } else if (includeArchived !== 'true') {
        query.isArchived = { $ne: true };
      }

      // 1. Search by name, mobile number, customer ID, or email
      if (search && search.trim()) {
        const s = search.trim();
        const regex = new RegExp(s, 'i');
        const orConditions = [{ name: regex }, { phone: regex }, { email: regex }];

        const cleanDigits = normalizePhoneNumber(s);
        if (cleanDigits && cleanDigits.length >= 3) {
          orConditions.push({ phone: new RegExp(cleanDigits) });
        }

        if (mongoose.Types.ObjectId.isValid(s)) {
          orConditions.push({ _id: new mongoose.Types.ObjectId(s) });
        }

        query.$or = orConditions;
      }

      // 2. Filters for purchase date and order status
      if (startDate || endDate || (orderStatus && orderStatus !== 'All')) {
        const orderFilter = { shopId };
        if (orderStatus && orderStatus !== 'All') {
          orderFilter.status = orderStatus.toLowerCase();
        }
        if (startDate || endDate) {
          orderFilter.orderDate = {};
          if (startDate) orderFilter.orderDate.$gte = new Date(startDate);
          if (endDate) orderFilter.orderDate.$lte = new Date(endDate);
        }

        const matchingCustomerIds = await Order.distinct('customerId', orderFilter);
        const validCustIds = matchingCustomerIds.filter((id) => id != null);
        query._id = { $in: validCustIds };
      }

      const parsedLimit = limit ? Math.max(1, Math.min(20000, parseInt(limit, 10) || 100)) : null;
      const parsedPage = page ? Math.max(1, parseInt(page, 10) || 1) : 1;

      let customerQuery = Customer.find(query).sort({ createdAt: -1 }).lean();
      if (parsedLimit !== null) {
        customerQuery = customerQuery.skip((parsedPage - 1) * parsedLimit).limit(parsedLimit);
      }

      const shopObjectId = mongoose.Types.ObjectId.isValid(shopId)
        ? new mongoose.Types.ObjectId(shopId)
        : shopId;

      const balanceMatch = {
        shopId: shopObjectId,
        status: { $ne: 'cancelled' },
        customerId: { $ne: null },
      };

      const [customers, totalCount, balanceRows] = await Promise.all([
        customerQuery,
        parsedLimit !== null ? Customer.countDocuments(query) : Promise.resolve(null),
        Order.aggregate([
          { $match: balanceMatch },
          { $group: { _id: '$customerId', outstandingBalance: { $sum: '$remainingAmount' } } },
        ]),
      ]);

      const balanceMap = new Map();
      for (const row of balanceRows) {
        if (row._id) {
          balanceMap.set(row._id.toString(), Math.round((row.outstandingBalance || 0) * 100) / 100);
        }
      }

      const customersWithBalance = customers.map((c) =>
        formatLeanCustomer(c, balanceMap.get(c._id.toString()) || 0)
      );

      const responseData = {
        customers: customersWithBalance,
        count: customersWithBalance.length,
      };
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

  // GET /api/v1/customers/:id — Get single customer with complete purchase history, prescriptions, ledger & live balance
  async getCustomerById(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const customer = await Customer.findOne({ _id: req.params.id, shopId });
      if (!customer) {
        throw AppError.notFound('Customer not found in this shop.', 'CUSTOMER_NOT_FOUND');
      }

      // Fetch all persisted orders for this customer under this shop
      const orders = await Order.find({ customerId: customer._id, shopId }).sort({ orderDate: -1 });

      let totalPurchases = 0;
      let totalCollected = 0;
      let totalRefunded = 0;
      let outstandingBalance = 0;
      let activeOrdersCount = 0;
      let completedOrdersCount = 0;
      let cancelledOrdersCount = 0;
      const allTransactions = [];

      for (const o of orders) {
        if (o.status !== 'cancelled') {
          totalPurchases = Math.round((totalPurchases + (o.total || o.totalCost || 0)) * 100) / 100;
          outstandingBalance = Math.round((outstandingBalance + (o.remainingAmount || 0)) * 100) / 100;
          if (o.deliveryStatus === 'delivered' || o.status === 'delivered' || o.status === 'completed') {
            completedOrdersCount++;
          } else {
            activeOrdersCount++;
          }
        } else {
          cancelledOrdersCount++;
        }

        totalCollected = Math.round((totalCollected + (o.paidAmount || 0)) * 100) / 100;
        totalRefunded = Math.round((totalRefunded + (o.refundedAmount || 0)) * 100) / 100;

        if (Array.isArray(o.payments)) {
          for (const p of o.payments) {
            allTransactions.push({
              ...(p.toObject ? p.toObject() : p),
              orderId: o._id,
              invoiceNumber: o.invoiceNumber,
            });
          }
        }
      }

      // Sort payment transactions chronologically descending
      allTransactions.sort((a, b) => new Date(b.date) - new Date(a.date));

      const stats = {
        totalPurchases,
        totalCollected,
        totalRefunded,
        outstandingBalance,
        totalOrders: orders.length,
        activeOrdersCount,
        completedOrdersCount,
        cancelledOrdersCount,
      };

      const customerObj = customer.toJSON();
      customerObj.outstandingBalance = outstandingBalance;

      return sendSuccess(res, 200, {
        customer: customerObj,
        orders,
        stats,
        transactions: allTransactions,
      });
    } catch (err) {
      next(err);
    }
  },

  // POST /api/v1/customers — Create a new customer with normalized phone duplicate prevention
  async createCustomer(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const { name, phone, email, address, city, notes, prescription } = req.body;

      if (!name || !name.trim()) {
        throw AppError.badRequest('Customer name is required.', 'NAME_REQUIRED');
      }

      const rawPhone = phone ? String(phone).trim() : '';
      const normalizedPhone = normalizePhoneNumber(rawPhone);
      const cleanPhone = normalizedPhone || rawPhone;

      if (cleanPhone) {
        // Check for duplicate in this shop
        const existing = await Customer.findOne({
          shopId,
          $or: [
            { phone: cleanPhone },
            { phone: rawPhone },
            ...(cleanPhone ? [{ phone: new RegExp(cleanPhone + '$') }] : []),
          ],
        });
        if (existing) {
          throw AppError.conflict(
            `A customer with mobile number ${cleanPhone} already exists in this shop (${existing.name}).`,
            'DUPLICATE_CUSTOMER_PHONE',
            {
              existingCustomer: {
                id: existing._id.toString(),
                name: existing.name,
                phone: existing.phone,
                address: existing.address,
                email: existing.email,
              },
            }
          );
        }
      }

      const formattedRx = formatPrescriptionPayload(prescription);

      const customer = await Customer.create({
        shopId,
        name: name.trim(),
        phone: cleanPhone,
        email: email ? email.trim().toLowerCase() : '',
        address: address ? address.trim() : '',
        city: city ? city.trim() : '',
        notes: notes ? notes.trim() : '',
        prescription: formattedRx || null,
        prescriptionHistory: formattedRx ? [formattedRx] : [],
      });

      return sendSuccess(res, 201, { customer, message: 'Customer created successfully.' });
    } catch (err) {
      if (err.code === 11000) {
        return next(
          AppError.conflict('A customer with this mobile number already exists in this shop.', 'DUPLICATE_CUSTOMER_PHONE')
        );
      }
      next(err);
    }
  },

  // PATCH /api/v1/customers/:id — Update customer details or prescription
  async updateCustomer(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const customer = await Customer.findOne({ _id: req.params.id, shopId });
      if (!customer) {
        throw AppError.notFound('Customer not found in this shop.', 'CUSTOMER_NOT_FOUND');
      }

      const { name, phone, email, address, city, notes, prescription } = req.body;

      if (phone !== undefined) {
        const rawPhone = String(phone).trim();
        const normalized = normalizePhoneNumber(rawPhone) || rawPhone;
        if (normalized && normalized !== customer.phone) {
          const duplicate = await Customer.findOne({
            shopId,
            phone: normalized,
            _id: { $ne: customer._id },
          });
          if (duplicate) {
            throw AppError.conflict(
              `Another customer already has phone number ${normalized}.`,
              'DUPLICATE_CUSTOMER_PHONE'
            );
          }
          customer.phone = normalized;
        } else if (!normalized) {
          customer.phone = '';
        }
      }

      if (name) customer.name = name.trim();
      if (email !== undefined) customer.email = email.trim().toLowerCase();
      if (address !== undefined) customer.address = address.trim();
      if (city !== undefined) customer.city = city.trim();
      if (notes !== undefined) customer.notes = notes.trim();

      if (prescription) {
        const formattedRx = formatPrescriptionPayload(prescription);
        if (formattedRx) {
          if (customer.prescription) {
            customer.prescriptionHistory.unshift(customer.prescription);
          }
          customer.prescription = formattedRx;
        }
      }

      await customer.save();
      return sendSuccess(res, 200, { customer, message: 'Customer updated successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/customers/:id/archive — Archive customer (Owner authorized)
  async archiveCustomer(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const customer = await Customer.findOne({ _id: req.params.id, shopId });
      if (!customer) {
        throw AppError.notFound('Customer not found in this shop.', 'CUSTOMER_NOT_FOUND');
      }

      customer.isArchived = true;
      customer.archivedAt = new Date();
      customer.archivedBy = req.user.name || 'Owner';
      await customer.save();

      await AuditLog.create({
        shopId,
        action: 'CUSTOMER_ARCHIVED',
        targetType: 'Customer',
        targetId: customer._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: req.body.reason || 'Customer archived by owner',
        details: { customerName: customer.name, customerPhone: customer.phone },
      });

      return sendSuccess(res, 200, { customer, message: 'Customer archived successfully.' });
    } catch (err) {
      next(err);
    }
  },

  // PATCH /api/v1/customers/:id/unarchive — Unarchive customer (Owner authorized)
  async unarchiveCustomer(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const customer = await Customer.findOne({ _id: req.params.id, shopId });
      if (!customer) {
        throw AppError.notFound('Customer not found in this shop.', 'CUSTOMER_NOT_FOUND');
      }

      customer.isArchived = false;
      customer.archivedAt = null;
      customer.archivedBy = '';
      await customer.save();

      await AuditLog.create({
        shopId,
        action: 'CUSTOMER_UNARCHIVED',
        targetType: 'Customer',
        targetId: customer._id,
        userId: req.user.id || req.user._id,
        userName: req.user.name || 'Owner',
        userRole: req.user.role || 'owner',
        reason: req.body.reason || 'Customer unarchived by owner',
        details: { customerName: customer.name, customerPhone: customer.phone },
      });

      return sendSuccess(res, 200, { customer, message: 'Customer restored to active list.' });
    } catch (err) {
      next(err);
    }
  },

  // DELETE /api/v1/customers/:id — Delete customer (Protected against deleting financial records)
  async deleteCustomer(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const customer = await Customer.findOne({ _id: req.params.id, shopId });
      if (!customer) {
        throw AppError.notFound('Customer not found in this shop.', 'CUSTOMER_NOT_FOUND');
      }

      // Check if customer has any linked bills or financial records
      const linkedOrders = await Order.countDocuments({ customerId: customer._id, shopId });
      if (linkedOrders > 0) {
        throw AppError.badRequest(
          `Cannot permanently delete customer "${customer.name}" with ${linkedOrders} historical financial record(s). Please use Archive Customer instead to preserve billing history.`,
          'CUSTOMER_HAS_FINANCIAL_RECORDS'
        );
      }

      await Customer.deleteOne({ _id: customer._id, shopId });
      return sendSuccess(res, 200, { message: 'Customer deleted successfully.', id: customer._id });
    } catch (err) {
      next(err);
    }
  },
};

