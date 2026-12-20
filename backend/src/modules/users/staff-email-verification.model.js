import mongoose from 'mongoose';

const staffEmailVerificationSchema = new mongoose.Schema(
  {
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: true,
      index: true,
    },
    email: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
      index: true,
    },
    otpHash: {
      type: String,
      required: true,
    },
    attempts: {
      type: Number,
      default: 0,
    },
    verificationTokenHash: {
      type: String,
      default: null,
    },
    verifiedAt: {
      type: Date,
      default: null,
    },
    consumedAt: {
      type: Date,
      default: null,
    },
    expiresAt: {
      type: Date,
      required: true,
      index: { expires: 0 }, // Automatic TTL cleanup by MongoDB
    },
  },
  {
    timestamps: true,
  }
);

staffEmailVerificationSchema.index({ shopId: 1, email: 1, consumedAt: 1, expiresAt: 1 });

export const StaffEmailVerification = mongoose.model(
  'StaffEmailVerification',
  staffEmailVerificationSchema
);

export default StaffEmailVerification;
