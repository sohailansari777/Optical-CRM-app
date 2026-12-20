import mongoose from 'mongoose';

const stockLogSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Shop ID is required for stock log'],
      index: true,
    },
    productName: {
      type: String,
      required: true,
      trim: true,
    },
    category: {
      type: String,
      default: 'Frame',
    },
    type: {
      type: String,
      enum: ['STOCK ADD', 'SALE DEDUCTION', 'ADJUSTMENT', 'RETURN', 'SALE RETURN', 'RESTOCK', 'DAMAGE'],
      required: true,
    },
    quantityChanged: {
      type: Number,
      required: true,
    },
    previousStock: {
      type: Number,
      required: true,
    },
    newStock: {
      type: Number,
      required: true,
    },
    reason: {
      type: String,
      trim: true,
      default: '',
    },
    createdBy: {
      type: String,
      trim: true,
      default: 'System',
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

stockLogSchema.index({ shopId: 1, createdAt: -1 });

export const StockLog = mongoose.model('StockLog', stockLogSchema);
export default StockLog;
