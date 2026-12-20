import mongoose from 'mongoose';

const auditLogSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: true,
      index: true,
    },
    action: {
      type: String,
      required: true,
      enum: [
        'ORDER_CREATED',
        'ORDER_CANCELLED',
        'ORDER_DELIVERY_UPDATED',
        'ORDER_UPDATED',
        'PAYMENT_RECORDED',
        'REFUND_ISSUED',
        'LOSS_RECORDED',
        'CUSTOMER_ARCHIVED',
        'CUSTOMER_UNARCHIVED',
        'STOCK_RESTOCKED',
        'STOCK_ADJUSTED',
        'FRAME_CREATED',
        'FRAME_UPDATED',
        'FRAME_DELETED',
        'LENS_STOCK_DELETED',
      ],
      index: true,
    },
    targetType: {
      type: String,
      required: true,
      enum: ['Order', 'Customer', 'Payment', 'Stock', 'Frame', 'LensStock', 'LensSection'],
    },
    targetId: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
      index: true,
    },
    userId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    userName: {
      type: String,
      required: true,
    },
    userRole: {
      type: String,
      required: true,
    },
    reason: {
      type: String,
      default: '',
      trim: true,
    },
    details: {
      type: mongoose.Schema.Types.Mixed,
      default: {},
    },
    timestamp: {
      type: Date,
      default: Date.now,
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

auditLogSchema.index({ shopId: 1, timestamp: -1 });
auditLogSchema.index({ shopId: 1, targetType: 1, targetId: 1 });

export const AuditLog = mongoose.model('AuditLog', auditLogSchema);
export default AuditLog;
