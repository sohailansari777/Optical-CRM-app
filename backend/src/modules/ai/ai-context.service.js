import mongoose from 'mongoose';
import { Customer } from '../customers/customer.model.js';
import { Order } from '../orders/order.model.js';
import { Frame } from '../inventory/frame.model.js';
import { LensSection } from '../lenses/lens-section.model.js';
import { Shop } from '../shops/shop.model.js';

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const STOP_WORDS = new Set([
  'the', 'and', 'for', 'with', 'are', 'was', 'were', 'what', 'when', 'where', 'which',
  'who', 'how', 'why', 'show', 'give', 'tell', 'list', 'find', 'check', 'get', 'have',
  'has', 'had', 'this', 'that', 'from', 'about', 'into', 'mera', 'meri', 'mere', 'kya',
  'hai', 'hain', 'tha', 'thi', 'aur', 'kaise', 'kitna', 'kitni', 'kitne', 'batao',
  'dikhao', 'please', 'today', 'week', 'month', 'sales', 'sale', 'revenue', 'stock',
  'low', 'frame', 'frames', 'lens', 'lenses', 'customer', 'customers', 'order', 'orders',
  'pending', 'due', 'dues', 'balance', 'cancel', 'cancelled', 'refund', 'loss', 'report',
  'shop', 'store', 'aaj', 'kal', 'mahina', 'hafta', 'udhaar', 'baki', 'rupee', 'rupees',
  'amount', 'total', 'count', 'all', 'sab', 'ka', 'ki', 'ke', 'ko', 'me', 'mein', 'se',
  'par', 'pe', 'hi', 'bhi', 'nahi', 'kar', 'karo', 'karen', 'do', 'de', 'ab', 'abhi',
]);

function _escapeRegex(text) {
  return String(text).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function _istBoundaries() {
  const nowUtc = Date.now();
  const istNow = new Date(nowUtc + IST_OFFSET_MS);
  const y = istNow.getUTCFullYear();
  const m = istNow.getUTCMonth();
  const d = istNow.getUTCDate();
  const startOfToday = new Date(Date.UTC(y, m, d) - IST_OFFSET_MS);
  const startOfMonth = new Date(Date.UTC(y, m, 1) - IST_OFFSET_MS);
  const startOf7Days = new Date(startOfToday.getTime() - 6 * 24 * 60 * 60 * 1000);
  return { startOfToday, startOf7Days, startOfMonth };
}

function _round2(n) {
  return Math.round((Number(n) || 0) * 100) / 100;
}

function _formatRx(rx) {
  if (!rx) return '';
  const r = [rx.sphRight, rx.cylRight, rx.axisRight, rx.addRight].some(Boolean)
    ? `OD(${rx.sphRight || '-'}/${rx.cylRight || '-'}/${rx.axisRight || '-'}${rx.addRight ? `+${rx.addRight}` : ''})`
    : '';
  const l = [rx.sphLeft, rx.cylLeft, rx.axisLeft, rx.addLeft].some(Boolean)
    ? `OS(${rx.sphLeft || '-'}/${rx.cylLeft || '-'}/${rx.axisLeft || '-'}${rx.addLeft ? `+${rx.addLeft}` : ''})`
    : '';
  return [r, l].filter(Boolean).join(' ');
}

function _extractSearchTerms(query) {
  const digits = query.replace(/\D/g, '');
  const words = query
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter((w) => w.length >= 3 && !STOP_WORDS.has(w) && !/^\d+$/.test(w))
    .slice(0, 3);
  return { phoneDigits: digits.length >= 4 ? digits.slice(-10) : '', words };
}

/**
 * Builds an ultra-compact, role-aware plain-text snapshot of the shop's live MongoDB
 * data, adding only the targeted micro-slice matching the user's question.
 * Keeps prompt token count minimal even for shops with 10,000+ records.
 */
export const buildCompactShopContext = async ({ shopId, role, message }) => {
  const sid = new mongoose.Types.ObjectId(String(shopId));
  const q = String(message || '').toLowerCase();
  const canViewFinancials = role === 'owner' || role === 'manager';
  const contextTags = ['summary'];
  const lines = [];

  const [shop, activeCustomers, frameStats, lensSectionsCount] = await Promise.all([
    Shop.findById(sid).select('name currencySymbol currencyCode timezone').lean(),
    Customer.countDocuments({ shopId: sid, isArchived: { $ne: true } }),
    Frame.aggregate([
      { $match: { shopId: sid } },
      {
        $group: {
          _id: null,
          totalSkus: { $sum: 1 },
          totalQty: { $sum: '$stockQuantity' },
          lowOrOut: {
            $sum: { $cond: [{ $lte: ['$stockQuantity', '$minStockAlert'] }, 1, 0] },
          },
          outOfStock: {
            $sum: { $cond: [{ $lte: ['$stockQuantity', 0] }, 1, 0] },
          },
        },
      },
    ]),
    LensSection.countDocuments({ shopId: sid }),
  ]);

  const sym = shop?.currencySymbol || '₹';
  const fStat = frameStats[0] || { totalSkus: 0, totalQty: 0, lowOrOut: 0, outOfStock: 0 };

  lines.push(
    `SHOP:${shop?.name || 'Optical Shop'}|CUR:${sym}|ROLE:${role}|CUST_ACTIVE:${activeCustomers}|FRAMES:${fStat.totalSkus}(qty=${fStat.totalQty},low=${fStat.lowOrOut},out=${fStat.outOfStock})|LENS_BOXES:${lensSectionsCount}`
  );

  // Order & financial summary (owner/manager only for money metrics)
  const { startOfToday, startOf7Days, startOfMonth } = _istBoundaries();
  const [orderSummary] = await Order.aggregate([
    { $match: { shopId: sid } },
    {
      $group: {
        _id: null,
        totalOrders: { $sum: 1 },
        activeOrders: { $sum: { $cond: [{ $ne: ['$status', 'cancelled'] }, 1, 0] } },
        cancelledOrders: { $sum: { $cond: [{ $eq: ['$status', 'cancelled'] }, 1, 0] } },
        pendingOrders: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gt: ['$remainingAmount', 0] },
                ],
              },
              1,
              0,
            ],
          },
        },
        pendingDueTotal: {
          $sum: {
            $cond: [{ $ne: ['$status', 'cancelled'] }, '$remainingAmount', 0],
          },
        },
        todayCount: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfToday] },
                ],
              },
              1,
              0,
            ],
          },
        },
        todayCollected: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfToday] },
                ],
              },
              '$paidAmount',
              0,
            ],
          },
        },
        todayBilled: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfToday] },
                ],
              },
              '$total',
              0,
            ],
          },
        },
        weekCollected: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOf7Days] },
                ],
              },
              '$paidAmount',
              0,
            ],
          },
        },
        monthCount: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfMonth] },
                ],
              },
              1,
              0,
            ],
          },
        },
        monthBilled: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfMonth] },
                ],
              },
              '$total',
              0,
            ],
          },
        },
        monthCollected: {
          $sum: {
            $cond: [
              {
                $and: [
                  { $ne: ['$status', 'cancelled'] },
                  { $gte: ['$orderDate', startOfMonth] },
                ],
              },
              '$paidAmount',
              0,
            ],
          },
        },
        refundedTotal: { $sum: '$refundedAmount' },
        pendingRefundTotal: { $sum: '$pendingRefundAmount' },
        actualLossTotal: { $sum: '$cancellation.actualLoss' },
      },
    },
  ]);

  const oSum = orderSummary || {
    totalOrders: 0,
    activeOrders: 0,
    cancelledOrders: 0,
    pendingOrders: 0,
    pendingDueTotal: 0,
    todayCount: 0,
    todayBilled: 0,
    todayCollected: 0,
    weekCollected: 0,
    monthCount: 0,
    monthBilled: 0,
    monthCollected: 0,
    refundedTotal: 0,
    pendingRefundTotal: 0,
    actualLossTotal: 0,
  };

  if (canViewFinancials) {
    lines.push(
      `ORDERS:total=${oSum.totalOrders},active=${oSum.activeOrders},cancelled=${oSum.cancelledOrders},with_due=${oSum.pendingOrders},due_total=${sym}${_round2(oSum.pendingDueTotal)}`
    );
    lines.push(
      `SALES_IST:today=${oSum.todayCount}(billed=${sym}${_round2(oSum.todayBilled)},paid=${sym}${_round2(oSum.todayCollected)})|7d_paid=${sym}${_round2(oSum.weekCollected)}|month=${oSum.monthCount}(billed=${sym}${_round2(oSum.monthBilled)},paid=${sym}${_round2(oSum.monthCollected)})`
    );
  } else {
    lines.push(
      `ORDERS:total=${oSum.totalOrders},active=${oSum.activeOrders},cancelled=${oSum.cancelledOrders},with_due=${oSum.pendingOrders}`
    );
  }

  // Targeted micro-slice 1: Pending dues / partial / unpaid (owner/manager only)
  const wantsDues = /(due|dues|pending|balance|udhaar|udhar|baki|partial|unpaid|remaining)/.test(q);
  if (wantsDues && canViewFinancials) {
    contextTags.push('dues');
    const dueOrders = await Order.find({
      shopId: sid,
      status: { $ne: 'cancelled' },
      remainingAmount: { $gt: 0 },
    })
      .sort({ remainingAmount: -1 })
      .limit(8)
      .select('invoiceNumber customerName customerPhone total paidAmount remainingAmount status')
      .lean();
    if (dueOrders.length > 0) {
      lines.push(
        `TOP_DUES:` +
          dueOrders
            .map(
              (o) =>
                `${o.invoiceNumber}|${o.customerName}${o.customerPhone ? `(${o.customerPhone})` : ''}|due=${sym}${_round2(o.remainingAmount)}/${sym}${_round2(o.total)}`
            )
            .join('; ')
      );
    }
  }

  // Targeted micro-slice 2: Frames & low stock
  const wantsStock = /(stock|low|frame|frames|reorder|inventory|out of stock|khatam|empty|sku)/.test(q);
  if (wantsStock) {
    contextTags.push('stock');
    const lowFrames = await Frame.find({
      shopId: sid,
      $expr: { $lte: ['$stockQuantity', '$minStockAlert'] },
    })
      .sort({ stockQuantity: 1 })
      .limit(8)
      .select('name brand sku stockQuantity minStockAlert sellingPrice')
      .lean();
    if (lowFrames.length > 0) {
      lines.push(
        `LOW_FRAMES:` +
          lowFrames
            .map((f) => `${f.brand} ${f.name}[${f.sku}] qty=${f.stockQuantity}/${f.minStockAlert} ${sym}${f.sellingPrice}`)
            .join('; ')
      );
    }
  }

  // Targeted micro-slice 3: Lenses
  const wantsLens = /(lens|lenses|box|spreadsheet|power|coating|pg|blue|bifocal|progressive)/.test(q);
  if (wantsLens) {
    contextTags.push('lenses');
    const lensSections = await LensSection.find({ shopId: sid })
      .limit(6)
      .select('name boxNumber category rows')
      .lean();
    if (lensSections.length > 0) {
      lines.push(
        `LENS_BOXES:` +
          lensSections
            .map((s) => `${s.name}${s.boxNumber ? `(Box ${s.boxNumber})` : ''}:${Array.isArray(s.rows) ? s.rows.length : 0}rows`)
            .join('; ')
      );
    }
  }

  // Targeted micro-slice 4: Cancellations / refunds / loss (owner/manager only)
  const wantsCancel = /(cancel|cancelled|canceled|refund|loss|nuksan|return)/.test(q);
  if (wantsCancel && canViewFinancials) {
    contextTags.push('cancellations');
    lines.push(
      `CANCEL_STATS:count=${oSum.cancelledOrders},refunded=${sym}${_round2(oSum.refundedTotal)},pending_refund=${sym}${_round2(oSum.pendingRefundTotal)},actual_loss=${sym}${_round2(oSum.actualLossTotal)}`
    );
    const cancelledOrders = await Order.find({ shopId: sid, status: 'cancelled' })
      .sort({ 'cancellation.cancelledAt': -1, updatedAt: -1 })
      .limit(5)
      .select('invoiceNumber customerName total refundedAmount pendingRefundAmount cancellation.actualLoss cancellation.reason')
      .lean();
    if (cancelledOrders.length > 0) {
      lines.push(
        `RECENT_CANCELLED:` +
          cancelledOrders
            .map(
              (o) =>
                `${o.invoiceNumber}|${o.customerName}|ref=${sym}${_round2(o.refundedAmount)}|loss=${sym}${_round2(o.cancellation?.actualLoss || 0)}${o.cancellation?.reason ? `|${o.cancellation.reason.slice(0, 30)}` : ''}`
            )
            .join('; ')
      );
    }
  }

  // Targeted micro-slice 5: Customer / order lookup by phone or name words
  const { phoneDigits, words } = _extractSearchTerms(q);
  if (phoneDigits || words.length > 0) {
    const custOr = [];
    if (phoneDigits) custOr.push({ phone: { $regex: _escapeRegex(phoneDigits) } });
    for (const w of words) {
      custOr.push({ name: { $regex: _escapeRegex(w), $options: 'i' } });
    }
    const matchedCustomers = await Customer.find({ shopId: sid, $or: custOr })
      .sort({ lastOrderDate: -1 })
      .limit(5)
      .select('name phone totalOrdersCount totalSpent prescription')
      .lean();

    if (matchedCustomers.length > 0) {
      contextTags.push('customers');
      lines.push(
        `MATCH_CUST:` +
          matchedCustomers
            .map((c) => {
              const rx = _formatRx(c.prescription);
              const spentPart = canViewFinancials ? `,spent=${sym}${_round2(c.totalSpent)}` : '';
              return `${c.name}${c.phone ? `(${c.phone})` : ''}[ord=${c.totalOrdersCount || 0}${spentPart}${rx ? `,rx:${rx}` : ''}]`;
            })
            .join('; ')
      );
    }

    const orderOr = [];
    if (phoneDigits) orderOr.push({ customerPhone: { $regex: _escapeRegex(phoneDigits) } });
    for (const w of words) {
      orderOr.push({ customerName: { $regex: _escapeRegex(w), $options: 'i' } });
      orderOr.push({ invoiceNumber: { $regex: _escapeRegex(w), $options: 'i' } });
    }
    const matchedOrders = await Order.find({ shopId: sid, $or: orderOr })
      .sort({ orderDate: -1 })
      .limit(5)
      .select('invoiceNumber customerName total paidAmount remainingAmount status orderDate')
      .lean();

    if (matchedOrders.length > 0) {
      contextTags.push('orders');
      lines.push(
        `MATCH_ORD:` +
          matchedOrders
            .map((o) => {
              const dateStr = o.orderDate ? new Date(o.orderDate).toISOString().slice(0, 10) : '';
              const amtPart = canViewFinancials
                ? `,paid=${sym}${_round2(o.paidAmount)}/${sym}${_round2(o.total)},due=${sym}${_round2(o.remainingAmount)}`
                : '';
              return `${o.invoiceNumber}|${o.customerName}|${o.status}|${dateStr}${amtPart}`;
            })
            .join('; ')
      );
    }
  }

  return {
    contextText: lines.join('\n'),
    contextTags,
  };
};

export default {
  buildCompactShopContext,
};
