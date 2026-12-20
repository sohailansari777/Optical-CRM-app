import mongoose from 'mongoose';

const columnSchema = new mongoose.Schema(
  {
    columnId: { type: String, required: true },
    name: { type: String, required: true, trim: true },
    type: {
      type: String,
      enum: ['text', 'number', 'currency', 'stock', 'dropdown'],
      default: 'text',
    },
    required: { type: Boolean, default: false },
    isStockLinked: { type: Boolean, default: false },
    options: { type: [String], default: [] },
  },
  { _id: false }
);

const rowSchema = new mongoose.Schema(
  {
    rowId: { type: String, required: true },
    cells: {
      type: Map,
      of: String,
      default: {},
    },
  },
  { _id: false }
);

const lensSectionSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: true,
      index: true,
    },
    name: {
      type: String,
      required: [true, 'Lens section name is required'],
      trim: true,
    },
    boxNumber: {
      type: String,
      trim: true,
      default: '',
    },
    category: {
      type: String,
      trim: true,
      default: '',
    },
    columns: {
      type: [columnSchema],
      default: [],
    },
    rows: {
      type: [rowSchema],
      default: [],
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        ret.sectionId = ret._id;
        delete ret.__v;
        return ret;
      },
    },
  }
);

lensSectionSchema.index({ shopId: 1, name: 1 }, { unique: true });

export const LensSection = mongoose.model('LensSection', lensSectionSchema);
export default LensSection;
