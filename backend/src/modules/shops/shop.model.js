import mongoose from 'mongoose';

const shopSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: [true, 'Shop name is required'],
      trim: true,
      minlength: [2, 'Shop name must be at least 2 characters'],
      maxlength: [100, 'Shop name cannot exceed 100 characters'],
    },
    email: {
      type: String,
      trim: true,
      lowercase: true,
      default: '',
    },
    phone: {
      type: String,
      required: [true, 'Shop phone number is required'],
      trim: true,
    },
    address: {
      type: String,
      trim: true,
      default: '',
    },
    logoUrl: {
      type: String,
      trim: true,
      default: '',
    },
    countryCode: {
      type: String,
      trim: true,
      uppercase: true,
      default: 'IN',
      maxlength: 2,
    },
    currency: {
      type: String,
      trim: true,
      uppercase: true,
      default: 'INR',
      maxlength: 3,
    },
    currencyCode: {
      type: String,
      trim: true,
      uppercase: true,
      default: 'INR',
      maxlength: 3,
    },
    currencySymbol: {
      type: String,
      trim: true,
      default: '₹',
      maxlength: 5,
    },
    locale: {
      type: String,
      trim: true,
      default: 'en_IN',
      maxlength: 10,
    },
    timezone: {
      type: String,
      trim: true,
      default: 'Asia/Kolkata',
    },
    settings: {
      taxPercentage: { type: Number, default: 0, min: 0, max: 100 },
      invoicePrefix: { type: String, default: 'INV-', trim: true },
      receiptFooterNote: { type: String, default: 'Thank you for your visit!', trim: true },
      enableWhatsAppAlerts: { type: Boolean, default: false },
    },
    aiConfig: {
      geminiApiKeyEncrypted: { type: String, default: '', select: false },
      geminiKeyPreview: { type: String, default: '' },
      model: { type: String, default: 'gemini-3.5-flash-lite', trim: true },
      updatedAt: { type: Date, default: null },
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        if (ret.aiConfig) {
          delete ret.aiConfig.geminiApiKeyEncrypted;
        }
        delete ret.__v;
        return ret;
      },
    },
  }
);

// Indexes
shopSchema.index({ createdAt: -1 });

export const Shop = mongoose.model('Shop', shopSchema);
export default Shop;
