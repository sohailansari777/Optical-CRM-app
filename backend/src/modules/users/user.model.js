import mongoose from 'mongoose';

const userSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: [true, 'User name is required'],
      trim: true,
      minlength: [2, 'Name must be at least 2 characters'],
      maxlength: [100, 'Name cannot exceed 100 characters'],
    },
    email: {
      type: String,
      required: [true, 'User email is required'],
      trim: true,
      lowercase: true,
      match: [/^\S+@\S+\.\S+$/, 'Please provide a valid email address'],
    },
    mobile: {
      type: String,
      trim: true,
      default: '',
    },
    firebaseUid: {
      type: String,
      trim: true,
    },
    googleId: {
      type: String,
      trim: true,
    },
    photoUrl: {
      type: String,
      trim: true,
      default: '',
    },
    passwordHash: {
      type: String,
      default: null,
    },
    role: {
      type: String,
      enum: {
        values: ['owner', 'manager', 'staff'],
        message: '{VALUE} is not a supported user role',
      },
      default: 'staff',
    },
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      required: [true, 'Associated shop ID is required'],
    },
    isActive: {
      type: Boolean,
      default: true,
    },
    emailVerified: {
      type: Boolean,
      default: false,
    },
  },
  {
    timestamps: true,
    toJSON: {
      virtuals: true,
      transform: (doc, ret) => {
        ret.id = ret._id;
        delete ret.passwordHash; // Critical: Never expose passwordHash in API responses
        delete ret.__v;
        return ret;
      },
    },
  }
);

// Indexes: Unique normalized email, partial unique firebaseUid, and compound indexes
userSchema.index({ email: 1 }, { unique: true });
userSchema.index(
  { firebaseUid: 1 },
  { unique: true, partialFilterExpression: { firebaseUid: { $type: 'string' } } }
);
userSchema.index(
  { googleId: 1 },
  { unique: true, partialFilterExpression: { googleId: { $type: 'string' } } }
);
userSchema.index({ shopId: 1, role: 1 });
userSchema.index({ shopId: 1, isActive: 1 });

export const User = mongoose.model('User', userSchema);
export default User;

