import mongoose from 'mongoose';
import { prescriptionSchema } from '../customers/customer.model.js';


const orderItemSchema = new mongoose.Schema(
  {
    title: { type: String, required: true, trim: true },
    category: {
      type: String,
      enum: ['Frame', 'Lens', 'Coating', 'Accessory', 'Service', 'General'],
      required: true,
    },
    price: { type: Number, required: true, min: 0 },
    quantity: { type: Number, default: 1, min: 1 },
    productId: { type: mongoose.Schema.Types.ObjectId, ref: 'Frame', default: null },
  },
  { _id: true }
);

const orderSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Shop ID is required for order'],
      index: true,
    },
    invoiceNumber: {
      type: String,
      required: [true, 'Invoice number is required'],
      trim: true,
      index: true,
    },
    customerId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Customer',
      required: false,
      default: null,
      index: true,
    },
    customerName: {
      type: String,
      required: true,
      trim: true,
    },
    customerPhone: {
      type: String,
      required: false,
      default: '',
      trim: true,
    },
    customerAddress: {
      type: String,
      default: '',
      trim: true,
    },
    frameName: {
      type: String,
      default: '',
      trim: true,
    },
    lensName: {
      type: String,
      default: '',
      trim: true,
    },
    totalCost: {
      type: Number,
      default: 0,
      min: 0,
    },
    advancePaid: {
      type: Number,
      default: 0,
      min: 0,
    },
    balanceDue: {
      type: Number,
      default: 0,
      min: 0,
    },
    prescription: {
      type: prescriptionSchema,
      default: null,
    },
    items: {
      type: [orderItemSchema],
      default: [],
    },
    subtotal: {
      type: Number,
      required: true,
      min: 0,
    },
    discount: {
      type: Number,
      default: 0,
      min: 0,
    },
    tax: {
      type: Number,
      default: 0,
      min: 0,
    },
    total: {
      type: Number,
      required: true,
      min: 0,
    },
    paidAmount: {
      type: Number,
      default: 0,
      min: 0,
    },
    remainingAmount: {
      type: Number,
      default: 0,
      min: 0,
    },
    costPrice: {
      type: Number,
      default: 0,
      min: 0,
    },
    refundedAmount: {
      type: Number,
      default: 0,
      min: 0,
    },
    pendingRefundAmount: {
      type: Number,
      default: 0,
      min: 0,
    },
    payments: {
      type: [
        new mongoose.Schema(
          {
            transactionId: { type: String, required: true },
            type: {
              type: String,
              enum: ['advance', 'payment', 'refund', 'refund_reversal', 'cancellation', 'loss', 'status_change', 'delivery'],
              required: true,
            },
            amount: { type: Number, required: true, min: 0 },
            paymentMethod: {
              type: String,
              enum: ['cash', 'upi', 'card', 'bank_transfer', 'credit', 'other'],
              default: 'cash',
            },
            date: { type: Date, default: Date.now },
            notes: { type: String, default: '', trim: true },
            recordedBy: { type: String, default: 'Staff' },
            userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
            reference: { type: String, default: '', trim: true },
            idempotencyKey: { type: String, default: null, trim: true },
          },
          { _id: true }
        ),
      ],
      default: [],
    },
    paymentStatus: {
      type: String,
      enum: ['paid', 'partial', 'unpaid', 'partially_paid', 'pending', 'refund_pending', 'partially_refunded', 'refunded'],
      default: 'paid',
    },
    paymentMethod: {
      type: String,
      enum: ['cash', 'upi', 'card', 'bank_transfer', 'credit', 'other'],
      default: 'cash',
    },
    orderDate: {
      type: Date,
      default: Date.now,
      index: true,
    },
    deliveryDate: {
      type: Date,
      default: null,
    },
    deliveryStatus: {
      type: String,
      enum: ['pending', 'in_lab', 'ready_for_pickup', 'delivered', 'returned', 'cancelled'],
      default: 'pending',
    },
    status: {
      type: String,
      enum: [
        'draft',
        'pending',
        'confirmed',
        'in_progress',
        'in_lab',
        'ready_for_pickup',
        'ready',
        'delivered',
        'completed',
        'cancelled',
      ],
      default: 'confirmed',
    },
    cancellation: {
      cancelledAt: { type: Date, default: null },
      cancelledBy: { type: String, default: '' },
      reason: { type: String, default: '' },
      refundAmount: { type: Number, default: 0 },
      pendingRefundAmount: { type: Number, default: 0 },
      isRefundPending: { type: Boolean, default: false },
      nonRefundableCharge: { type: Number, default: 0 },
      incurredCost: { type: Number, default: 0 },
      recoveries: { type: Number, default: 0 },
      actualLoss: { type: Number, default: 0 },
      restocked: { type: Boolean, default: false },
    },
    losses: {
      type: [
        new mongoose.Schema(
          {
            lossId: { type: String, required: true },
            category: { type: String, required: true, trim: true },
            amount: { type: Number, required: true, min: 0 },
            description: { type: String, required: true, trim: true },
            reference: { type: String, default: '', trim: true },
            recordedBy: { type: String, default: 'Owner' },
            recordedAt: { type: Date, default: Date.now },
            approvalStatus: {
              type: String,
              enum: ['approved', 'pending_approval', 'rejected'],
              default: 'approved',
            },
            approvedBy: { type: String, default: '' },
            approvedAt: { type: Date, default: null },
            isReversed: { type: Boolean, default: false },
            reversalReason: { type: String, default: '' },
            reversedBy: { type: String, default: '' },
            reversedAt: { type: Date, default: null },
          },
          { _id: true }
        ),
      ],
      default: [],
    },
    notes: {
      type: String,
      trim: true,
      default: '',
    },
    inventoryDeducted: {
      type: Boolean,
      default: false,
    },
    idempotencyKey: {
      type: String,
      default: null,
      trim: true,
      index: true,
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        delete ret.__v;
        return ret;
      },
    },
  }
);

orderSchema.index({ shopId: 1, invoiceNumber: 1 }, { unique: true });
orderSchema.index({ shopId: 1, orderDate: -1 });
orderSchema.index({ shopId: 1, customerId: 1 });

export const Order = mongoose.model('Order', orderSchema);
export default Order;
