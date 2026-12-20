import crypto from 'node:crypto';
import env from '../../config/env.js';
import { AppError } from '../../utils/app-error.js';
import { hashPassword } from '../../utils/password.js';
import { InstallationState } from './installation.model.js';
import { Shop } from '../shops/shop.model.js';
import { User } from '../users/user.model.js';

const SINGLETON_KEY = 'OPTIC_INSTALLATION_SINGLETON';

/**
 * Compare two secret strings using timing-safe buffer comparison
 */
const verifySecretConstantTime = (providedSecret, actualSecret) => {
  if (!providedSecret || !actualSecret) return false;
  const providedBuffer = Buffer.from(providedSecret);
  const actualBuffer = Buffer.from(actualSecret);
  if (providedBuffer.length !== actualBuffer.length) {
    return false;
  }
  return crypto.timingSafeEqual(providedBuffer, actualBuffer);
};

export class SetupService {
  /**
   * Check whether this installation has already been bootstrapped
   */
  async getStatus() {
    const state = await InstallationState.findOne({ singletonKey: SINGLETON_KEY });
    return {
      isInitialized: Boolean(state && state.isInitialized),
      initializedAt: state?.initializedAt || null,
    };
  }

  /**
   * Atomically initialize the shop and primary owner account
   */
  async initializeOwner({ setupSecret, shop: shopData, owner: ownerData }) {
    // 1. Verify high-entropy setup secret using constant-time comparison
    if (!verifySecretConstantTime(setupSecret, env.SETUP_SECRET)) {
      throw AppError.forbidden('Invalid setup secret. Installation denied.', 'INVALID_SETUP_SECRET');
    }

    // 2. Check if installation is already initialized
    const existingState = await InstallationState.findOne({ singletonKey: SINGLETON_KEY });
    if (existingState && existingState.isInitialized) {
      throw AppError.conflict(
        'OptiManager has already been initialized on this deployment. Additional owners cannot be created via the setup endpoint.',
        'ALREADY_INITIALIZED'
      );
    }

    // Also check if any owners already exist in the database as an extra safety guarantee
    const existingOwner = await User.findOne({ role: 'owner' });
    if (existingOwner) {
      // Synchronize installation state if it was somehow out of sync
      await InstallationState.findOneAndUpdate(
        { singletonKey: SINGLETON_KEY },
        { isInitialized: true, initializedAt: new Date(), initialOwnerId: existingOwner._id },
        { upsert: true }
      );
      throw AppError.conflict(
        'An owner account already exists. Setup cannot be re-executed.',
        'ALREADY_INITIALIZED'
      );
    }

    // 3. Atomically acquire the initialization lock
    const lock = await InstallationState.findOneAndUpdate(
      { singletonKey: SINGLETON_KEY, isInitialized: false },
      { $set: { isInitialized: true, initializedAt: new Date() } },
      { upsert: true, new: true, setDefaultsOnInsert: true }
    );

    try {
      // 4. Create the Shop
      const shop = await Shop.create({
        name: shopData.name,
        phone: shopData.phone,
        email: shopData.email || '',
        address: shopData.address || '',
        currency: shopData.currency || 'INR',
        currencyCode: shopData.currencyCode || 'INR',
        currencySymbol: shopData.currencySymbol || '₹',
        countryCode: shopData.countryCode || 'IN',
        locale: shopData.locale || 'en_IN',
        timezone: shopData.timezone || 'Asia/Kolkata',
      });

      // 5. Hash owner password with Argon2id if provided
      const passwordHash = ownerData.password ? await hashPassword(ownerData.password) : null;

      // 6. Create the primary Owner User
      const ownerDataToCreate = {
        name: ownerData.name,
        email: ownerData.email.toLowerCase(),
        mobile: ownerData.mobile || '',
        passwordHash,
        role: 'owner',
        shopId: shop._id,
        isActive: true,
      };
      if (ownerData.firebaseUid) {
        ownerDataToCreate.firebaseUid = ownerData.firebaseUid;
      }
      const owner = await User.create(ownerDataToCreate);



      // 7. Update lock with created shopId and initialOwnerId
      await InstallationState.updateOne(
        { singletonKey: SINGLETON_KEY },
        { $set: { shopId: shop._id, initialOwnerId: owner._id } }
      );

      return {
        shop: {
          id: shop._id,
          name: shop.name,
          phone: shop.phone,
          currency: shop.currency,
          timezone: shop.timezone,
        },
        owner: {
          id: owner._id,
          name: owner.name,
          email: owner.email,
          role: owner.role,
        },
      };
    } catch (err) {
      // In case of fatal creation error, release initialization lock so installer can correct input
      await InstallationState.findOneAndUpdate(
        { singletonKey: SINGLETON_KEY },
        { $set: { isInitialized: false, initializedAt: null, shopId: null, initialOwnerId: null } }
      );
      throw err;
    }
  }
}

export const setupService = new SetupService();
export default setupService;
