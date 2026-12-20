import { Order } from '../orders/order.model.js';
import { Customer } from '../customers/customer.model.js';
import { Frame } from '../inventory/frame.model.js';
import { Shop } from '../shops/shop.model.js';
import { sendSuccess } from '../../utils/response.js';

export const dashboardController = {
  // GET /api/v1/dashboard/metrics — Real-time metrics aggregated strictly from shop's DB records
  async getMetrics(req, res, next) {
    try {
      const shopId = req.user.shopId;
      const shop = await Shop.findById(shopId);

      // Timezone aware boundary calculations for Asia/Kolkata (IST = UTC + 5h30m)
      const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
      const now = new Date();
      const nowIst = new Date(now.getTime() + IST_OFFSET_MS);

      const istYear = nowIst.getUTCFullYear();
      const istMonth = nowIst.getUTCMonth();
      const istDate = nowIst.getUTCDate();
      const istDayOfWeek = nowIst.getUTCDay(); // 0 = Sun, 1 = Mon...

      // Start & end of today in Asia/Kolkata
      const startOfToday = new Date(Date.UTC(istYear, istMonth, istDate, 0, 0, 0, 0) - IST_OFFSET_MS);
      const endOfToday = new Date(Date.UTC(istYear, istMonth, istDate, 23, 59, 59, 999) - IST_OFFSET_MS);

      // Week boundaries: Monday through Sunday in Asia/Kolkata
      const daysSinceMonday = (istDayOfWeek + 6) % 7;
      const startOfWeek = new Date(Date.UTC(istYear, istMonth, istDate - daysSinceMonday, 0, 0, 0, 0) - IST_OFFSET_MS);
      const endOfWeek = new Date(Date.UTC(istYear, istMonth, istDate - daysSinceMonday + 6, 23, 59, 59, 999) - IST_OFFSET_MS);

      // Month and Year boundaries in Asia/Kolkata
      const startOfMonth = new Date(Date.UTC(istYear, istMonth, 1, 0, 0, 0, 0) - IST_OFFSET_MS);
      const startOfYear = new Date(Date.UTC(istYear, 0, 1, 0, 0, 0, 0) - IST_OFFSET_MS);

      const { startDate, endDate } = req.query;

      // Aggregations strictly scoped by shopId
      const orderQuery = { shopId };
      if (startDate || endDate) {
        orderQuery.orderDate = {};
        if (startDate) orderQuery.orderDate.$gte = new Date(startDate);
        if (endDate) orderQuery.orderDate.$lte = new Date(endDate);
      }

      const [allOrders, customerCount, frames] = await Promise.all([
        Order.find(orderQuery).sort({ orderDate: -1 }).lean(),
        Customer.countDocuments({ shopId, isArchived: { $ne: true } }),
        Frame.find({ shopId }).lean(),
      ]);

      let todaySales = 0;
      let weeklySales = 0;
      let monthlySales = 0;
      let yearlySales = 0;
      let totalSales = 0;
      let pendingPayments = 0;

      let salesRevenue = 0;
      let amountCollected = 0;
      let outstandingBalance = 0;
      let totalRefunds = 0;
      let totalRefundsPending = 0;
      let totalCogs = 0;
      let hasCogsData = false;
      let totalActualLoss = 0;
      let cancelledOrdersCount = 0;
      let cancelledOrdersTotal = 0;

      let totalOrderValue = 0;
      const orderValueByStatus = {
        pending: 0,
        confirmed: 0,
        readyForPickup: 0,
        completed: 0,
        cancelled: 0,
      };

      let completedSales = 0;
      let completedOrdersCount = 0;

      // Filter out cancelled and refunded orders from recognized active revenue
      const validOrders = allOrders.filter(
        (o) => o.status !== 'cancelled' && o.paymentStatus !== 'refunded'
      );

      for (const o of allOrders) {
        const orderVal = Number(o.total || 0);
        totalOrderValue = Math.round((totalOrderValue + orderVal) * 100) / 100;

        // Separate order value by status
        if (o.status === 'cancelled') {
          orderValueByStatus.cancelled = Math.round((orderValueByStatus.cancelled + orderVal) * 100) / 100;
        } else if (o.status === 'delivered' || o.status === 'completed' || o.deliveryStatus === 'delivered') {
          orderValueByStatus.completed = Math.round((orderValueByStatus.completed + orderVal) * 100) / 100;
        } else if (o.status === 'ready_for_pickup' || o.deliveryStatus === 'ready_for_pickup') {
          orderValueByStatus.readyForPickup = Math.round((orderValueByStatus.readyForPickup + orderVal) * 100) / 100;
        } else if (o.status === 'pending' || o.status === 'draft') {
          orderValueByStatus.pending = Math.round((orderValueByStatus.pending + orderVal) * 100) / 100;
        } else {
          orderValueByStatus.confirmed = Math.round((orderValueByStatus.confirmed + orderVal) * 100) / 100;
        }

        // Completed sales rule: non-cancelled, delivered/completed order (counted exactly once)
        if (
          o.status !== 'cancelled' &&
          (o.status === 'delivered' || o.status === 'completed' || o.deliveryStatus === 'delivered')
        ) {
          completedSales = Math.round((completedSales + orderVal) * 100) / 100;
          completedOrdersCount += 1;
        }

        // Collect transactions
        if (o.payments && o.payments.length > 0) {
          for (const p of o.payments) {
            if (p.type === 'advance' || p.type === 'payment') {
              amountCollected = Math.round((amountCollected + Number(p.amount || 0)) * 100) / 100;
            } else if (p.type === 'refund') {
              totalRefunds = Math.round((totalRefunds + Number(p.amount || 0)) * 100) / 100;
            }
          }
        } else {
          // Fallback if no payment array on legacy test records
          amountCollected = Math.round((amountCollected + Number(o.paidAmount || 0)) * 100) / 100;
          totalRefunds = Math.round((totalRefunds + Number(o.refundedAmount || 0)) * 100) / 100;
        }

        // Pending refunds (not yet paid out, do NOT reduce cash collected)
        const pendingRef = Number(o.pendingRefundAmount || o.cancellation?.pendingRefundAmount || 0);
        if (pendingRef > 0) {
          totalRefundsPending = Math.round((totalRefundsPending + pendingRef) * 100) / 100;
        }

        if (o.status === 'cancelled') {
          cancelledOrdersCount += 1;
          cancelledOrdersTotal = Math.round((cancelledOrdersTotal + Number(o.total || 0)) * 100) / 100;
          if (o.cancellation && o.cancellation.actualLoss) {
            totalActualLoss = Math.round((totalActualLoss + Number(o.cancellation.actualLoss)) * 100) / 100;
          }
        } else {
          // Active non-cancelled order
          outstandingBalance = Math.round((outstandingBalance + Number(o.remainingAmount || 0)) * 100) / 100;

          if (o.costPrice && Number(o.costPrice) > 0) {
            totalCogs = Math.round((totalCogs + Number(o.costPrice)) * 100) / 100;
            hasCogsData = true;
          }
        }
      }

      let todayOrdersCount = 0;
      let weeklyOrdersCount = 0;
      let monthlyOrdersCount = 0;

      for (const o of validOrders) {
        totalSales = Math.round((totalSales + o.total) * 100) / 100;
        salesRevenue = Math.round((salesRevenue + o.total) * 100) / 100;
        pendingPayments = Math.round((pendingPayments + o.remainingAmount) * 100) / 100;

        const oDate = new Date(o.orderDate);
        if (oDate >= startOfToday && oDate <= endOfToday) {
          todaySales = Math.round((todaySales + o.total) * 100) / 100;
          todayOrdersCount += 1;
        }
        if (oDate >= startOfWeek && oDate <= endOfWeek) {
          weeklySales = Math.round((weeklySales + o.total) * 100) / 100;
          weeklyOrdersCount += 1;
        }
        if (oDate >= startOfMonth) {
          monthlySales = Math.round((monthlySales + o.total) * 100) / 100;
          monthlyOrdersCount += 1;
        }
        if (oDate >= startOfYear) yearlySales = Math.round((yearlySales + o.total) * 100) / 100;
      }

      const netCashCollections = Math.round((amountCollected - totalRefunds) * 100) / 100;
      const grossProfit = hasCogsData ? Math.round((salesRevenue - totalCogs) * 100) / 100 : null;
      const lowStockFramesCount = frames.filter(
        (f) => (f.stockQuantity ?? 0) <= (f.minStockAlert ?? 5)
      ).length;

      // Real chart data aggregation: 7 days of the current week in O(N) single pass
      const weeklyChart = [];
      const dayBuckets = new Map();
      const dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      for (let i = 6; i >= 0; i--) {
        const d = new Date(now.getTime() - i * 24 * 60 * 60 * 1000);
        const dayStart = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const dateKey = dayStart.toISOString().split('T')[0];
        dayBuckets.set(dateKey, {
          day: dayNames[d.getDay()],
          date: dateKey,
          revenue: 0,
        });
      }

      for (const o of validOrders) {
        const od = new Date(o.orderDate);
        const odDayStart = new Date(od.getFullYear(), od.getMonth(), od.getDate());
        const key = odDayStart.toISOString().split('T')[0];
        const bucket = dayBuckets.get(key);
        if (bucket) {
          bucket.revenue = Math.round((bucket.revenue + (o.total || 0)) * 100) / 100;
        }
      }

      for (const entry of dayBuckets.values()) {
        weeklyChart.push(entry);
      }

      return sendSuccess(res, 200, {
        metrics: {
          todaySales,
          todayOrdersCount,
          todayInvoicesCount: todayOrdersCount,
          weeklySales,
          weeklyOrdersCount,
          weeklyInvoicesCount: weeklyOrdersCount,
          monthlySales,
          monthlyOrdersCount,
          monthlyInvoicesCount: monthlyOrdersCount,
          yearlySales,
          totalSales,
          pendingPayments,
          salesRevenue,
          orderValue: {
            total: totalOrderValue,
            byStatus: orderValueByStatus,
          },
          paymentsReceived: amountCollected,
          amountCollected,
          refundsPaid: totalRefunds,
          refunds: totalRefunds,
          refundsPending: totalRefundsPending,
          netCashCollected: netCashCollections,
          netCashCollections,
          completedSales,
          completedOrdersCount,
          outstandingBalance,
          cogs: totalCogs,
          costDataUnavailable: !hasCogsData,
          grossProfit,
          actualLoss: totalActualLoss,
          cancelledOrders: {
            count: cancelledOrdersCount,
            totalAmount: cancelledOrdersTotal,
          },
          totalCustomers: customerCount,
          lowStockProducts: lowStockFramesCount,
          totalOrders: validOrders.length,
        },
        chart: {
          weekly: weeklyChart,
        },
        recentOrders: allOrders.slice(0, 5).map((o) => ({ ...o, id: o._id })),
        shop: {
          id: shop?._id,
          name: shop?.name,
          currency: shop?.currency || 'INR',
          currencySymbol: shop?.currencySymbol || '₹',
          locale: shop?.locale || 'en_IN',
          timezone: shop?.timezone || 'Asia/Kolkata',
          countryCode: shop?.countryCode || 'IN',
        },
      });

    } catch (err) {
      next(err);
    }
  },
};
