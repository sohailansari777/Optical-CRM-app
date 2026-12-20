import mongoose from 'mongoose';

/**
 * OptiManager Installation State Model
 * Guarantees atomic singleton state tracking for the shop deployment.
 * Prevents race conditions and multiple initializations.
 */
const installationStateSchema = new mongoose.Schema(
  {
    singletonKey: {
      type: String,
      required: true,
      unique: true,
      default: 'OPTIC_INSTALLATION_SINGLETON',
    },
    isInitialized: {
      type: Boolean,
      required: true,
      default: false,
    },
    initializedAt: {
      type: Date,
      default: null,
    },
    shopId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Shop',
      default: null,
    },
    initialOwnerId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      default: null,
    },
  },
  {
    timestamps: true,
  }
);

export const InstallationState = mongoose.model('InstallationState', installationStateSchema);
export default InstallationState;
