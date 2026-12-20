import mongoose from 'mongoose';

export const prescriptionSchema = new mongoose.Schema(
  {
    sphRight: { type: String, default: '', trim: true },
    cylRight: { type: String, default: '', trim: true },
    axisRight: { type: String, default: '', trim: true },
    addRight: { type: String, default: '', trim: true },
    visionRight: { type: String, default: '', trim: true },
    sphLeft: { type: String, default: '', trim: true },
    cylLeft: { type: String, default: '', trim: true },
    axisLeft: { type: String, default: '', trim: true },
    addLeft: { type: String, default: '', trim: true },
    visionLeft: { type: String, default: '', trim: true },
    pd: { type: String, default: '62', trim: true },
    doctorName: { type: String, default: '', trim: true },
    orderId: { type: mongoose.Schema.Types.ObjectId, ref: 'Order', default: null },
    orderInvoiceNumber: { type: String, default: '', trim: true },
    notes: { type: String, default: '', trim: true },
    date: { type: Date, default: Date.now },
  },
  {
    _id: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        ret.rightEye = {
          sph: ret.sphRight || '',
          cyl: ret.cylRight || '',
          axis: ret.axisRight || '',
          add: ret.addRight || '',
          vision: ret.visionRight || '',
          pd: ret.pd || '62',
        };
        ret.leftEye = {
          sph: ret.sphLeft || '',
          cyl: ret.cylLeft || '',
          axis: ret.axisLeft || '',
          add: ret.addLeft || '',
          vision: ret.visionLeft || '',
          pd: ret.pd || '62',
        };
        return ret;
      },
    },
  }
);

const customerSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Shop ID is required for customer'],
      index: true,
    },
    name: {
      type: String,
      required: [true, 'Customer name is required'],
      trim: true,
      minlength: [2, 'Customer name must be at least 2 characters'],
      maxlength: [100, 'Customer name cannot exceed 100 characters'],
    },
    phone: {
      type: String,
      required: false,
      trim: true,
      default: '',
      maxlength: [20, 'Phone number cannot exceed 20 characters'],
    },
    email: {
      type: String,
      trim: true,
      lowercase: true,
      default: '',
    },
    address: {
      type: String,
      trim: true,
      default: '',
    },
    city: {
      type: String,
      trim: true,
      default: '',
    },
    prescription: {
      type: prescriptionSchema,
      default: null,
    },
    prescriptionHistory: {
      type: [prescriptionSchema],
      default: [],
    },
    notes: {
      type: String,
      trim: true,
      default: '',
    },
    totalSpent: {
      type: Number,
      default: 0,
      min: [0, 'Total spent cannot be negative'],
    },
    totalOrdersCount: {
      type: Number,
      default: 0,
      min: [0, 'Total orders count cannot be negative'],
    },
    lastOrderDate: {
      type: Date,
      default: null,
    },
    isArchived: {
      type: Boolean,
      default: false,
      index: true,
    },
    archivedAt: {
      type: Date,
      default: null,
    },
    archivedBy: {
      type: String,
      default: '',
      trim: true,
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

// Prevent duplicate customers with the same phone in the same shop (when phone is provided)
customerSchema.index(
  { shopId: 1, phone: 1 },
  { unique: true, partialFilterExpression: { phone: { $gt: '' } } }
);
customerSchema.index({ shopId: 1, name: 1 });
customerSchema.index({ shopId: 1, createdAt: -1 });

export const Customer = mongoose.model('Customer', customerSchema);
export default Customer;
