import mongoose from 'mongoose';

const lensStockSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Shop ID is required for lens stock'],
      index: true,
    },
    sectionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'LensSection',
      default: null,
      index: true,
    },
    rowId: {
      type: String,
      trim: true,
      default: '',
    },
    boxNumber: {
      type: String,
      trim: true,
      default: '',
    },
    name: {
      type: String,
      required: [true, 'Lens name is required'],
      trim: true,
      maxlength: [120, 'Lens name cannot exceed 120 characters'],
    },
    lensType: {
      type: String,
      trim: true,
      default: 'Single Vision',
    },
    coating: {
      type: String,
      trim: true,
      default: '',
    },
    sph: {
      type: String,
      trim: true,
      default: '',
    },
    cyl: {
      type: String,
      trim: true,
      default: '',
    },
    add: {
      type: String,
      trim: true,
      default: '',
    },
    quantity: {
      type: Number,
      default: 0,
      min: [0, 'Stock quantity cannot be negative'],
    },
    minStockAlert: {
      type: Number,
      default: 5,
      min: [0, 'Reorder threshold cannot be negative'],
    },
    purchasePrice: {
      type: Number,
      default: 0,
      min: [0, 'Purchase cost cannot be negative'],
    },
    sellingPrice: {
      type: Number,
      required: [true, 'Selling price is required'],
      min: [0, 'Selling price cannot be negative'],
    },
    supplier: {
      type: String,
      trim: true,
      default: '',
    },
    sku: {
      type: String,
      trim: true,
      default: '',
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        ret.reorderThreshold = ret.minStockAlert;
        ret.costPrice = ret.purchasePrice;
        delete ret.__v;
        return ret;
      },
    },
  }
);

lensStockSchema.virtual('isLowStock').get(function () {
  return this.quantity > 0 && this.quantity <= this.minStockAlert;
});

lensStockSchema.virtual('isOutOfStock').get(function () {
  return this.quantity <= 0;
});

lensStockSchema.index({ shopId: 1, name: 1 });
lensStockSchema.index({ shopId: 1, sku: 1 });
lensStockSchema.index({ shopId: 1, boxNumber: 1 });
lensStockSchema.index({ shopId: 1, sectionId: 1 });

export const LensStock = mongoose.model('LensStock', lensStockSchema);
export default LensStock;
