import mongoose from 'mongoose';

const frameSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Shop ID is required for frame'],
      index: true,
    },
    name: {
      type: String,
      required: [true, 'Frame name is required'],
      trim: true,
      minlength: [2, 'Frame name must be at least 2 characters'],
      maxlength: [100, 'Frame name cannot exceed 100 characters'],
    },
    brand: {
      type: String,
      required: [true, 'Brand is required'],
      trim: true,
      maxlength: [50, 'Brand cannot exceed 50 characters'],
    },
    modelNumber: {
      type: String,
      trim: true,
      default: '',
    },
    sku: {
      type: String,
      required: [true, 'SKU is required'],
      trim: true,
      uppercase: true,
      maxlength: [50, 'SKU cannot exceed 50 characters'],
    },
    barcode: {
      type: String,
      trim: true,
      default: '',
    },
    category: {
      type: String,
      enum: ['Full Rim', 'Half Rim', 'Rimless', 'Kids', 'Sports', 'Sunglasses', 'Safety', 'Other'],
      default: 'Full Rim',
    },
    color: {
      type: String,
      trim: true,
      default: '',
    },
    size: {
      type: String,
      trim: true,
      default: '',
    },
    material: {
      type: String,
      trim: true,
      default: 'Acetate',
    },
    image: {
      type: String,
      trim: true,
      default: '',
    },
    supplier: {
      type: String,
      trim: true,
      default: '',
    },
    purchasePrice: {
      type: Number,
      required: [true, 'Purchase cost is required'],
      min: [0, 'Purchase price cannot be negative'],
    },
    sellingPrice: {
      type: Number,
      required: [true, 'Selling price is required'],
      min: [0, 'Selling price cannot be negative'],
    },
    stockQuantity: {
      type: Number,
      default: 0,
      min: [0, 'Stock quantity cannot be negative'],
    },
    minStockAlert: {
      type: Number,
      default: 5,
      min: [0, 'Minimum stock alert cannot be negative'],
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        ret.minimumStock = ret.minStockAlert;
        delete ret.__v;
        return ret;
      },
    },
  }
);

// Virtuals for stock status
frameSchema.virtual('isLowStock').get(function () {
  return this.stockQuantity > 0 && this.stockQuantity <= this.minStockAlert;
});

frameSchema.virtual('isOutOfStock').get(function () {
  return this.stockQuantity <= 0;
});

// Ensure SKU is unique per shop
frameSchema.index({ shopId: 1, sku: 1 }, { unique: true });
frameSchema.index({ shopId: 1, brand: 1 });
frameSchema.index({ shopId: 1, createdAt: -1 });

export const Frame = mongoose.model('Frame', frameSchema);
export default Frame;
