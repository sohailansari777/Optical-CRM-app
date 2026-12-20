
import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import mongoose from 'mongoose';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Session } from '../../src/modules/sessions/session.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

/**
 * Test Suite: Firebase Google Authentication — End-to-End Workflow
 *
 * Covers:
 * - Test A: New registration (auto-creates user + shop via Google Sign-In)
 * - Test B: Repeat login (reuses existing records, no duplicates)
 * - Test C: Persistent data (records survive app restart)
 * - Test D: Invalid authentication (missing/malformed/expired tokens, disabled accounts)
 * - Test E: Database and network failures (safe errors, no orphaned records)
 */
describe('Firebase Google Authentication — Full E2E Workflow', () => {
  let app;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    setMockTokenVerifier(null);
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();
    setMockTokenVerifier(null);
  });

  // ===================================================================
  // TEST A — New Registration (Auto-creates User + Shop)
  // ===================================================================
  describe('Test A — New Registration', () => {
    it('should auto-register a new shopkeeper with Google Sign-In and create user + shop records', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_new_owner_001',
        email: 'newshopkeeper@gmail.com',
        emailVerified: true,
        name: 'New Shopkeeper',
        photoUrl: 'https://lh3.googleusercontent.com/photo.jpg',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'valid_google_token_for_new_user' });

      expect(res.status).toBe(200);
      expect(res.body.success).toBe(true);
      expect(res.body.data.accessToken).toBeDefined();
      expect(res.body.data.refreshToken).toBeDefined();
      expect(res.body.data.expiresIn).toBeGreaterThan(0);

      // Verify user data
      expect(res.body.data.user.email).toBe('newshopkeeper@gmail.com');
      expect(res.body.data.user.role).toBe('owner');
      expect(res.body.data.user.name).toBe('New Shopkeeper');

      // Verify shop data
      expect(res.body.data.shop.name).toContain('Optical Shop');
      expect(res.body.data.shop.id).toBeDefined();

      // Query MongoDB directly and verify exactly ONE user record exists
      const users = await User.find({ email: 'newshopkeeper@gmail.com' });
      expect(users).toHaveLength(1);
      expect(users[0].firebaseUid).toBe('firebase_new_owner_001');
      expect(users[0].role).toBe('owner');
      expect(users[0].isActive).toBe(true);
      expect(users[0].shopId).toBeDefined();

      // Verify the associated shop exists
      const shop = await Shop.findById(users[0].shopId);
      expect(shop).not.toBeNull();
      expect(shop.name).toContain('Optical Shop');
      expect(shop.email).toBe('newshopkeeper@gmail.com');

      // Verify password is null (Google-only account)
      expect(users[0].passwordHash).toBeNull();
    });

    it('should generate a shop name from the display name', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_john_001',
        email: 'john.doe@gmail.com',
        emailVerified: true,
        name: 'John Doe',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'valid_google_token_for_john' });

      expect(res.status).toBe(200);
      expect(res.body.data.shop.name).toBe("John Doe's Optical Shop");
    });

    it('should use email prefix as name if display name is empty', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_noname_001',
        email: 'anonymoususer@gmail.com',
        emailVerified: true,
        name: '',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'valid_google_token_no_name' });

      expect(res.status).toBe(200);
      expect(res.body.data.user.name).toBe('anonymoususer');
    });
  });

  // ===================================================================
  // TEST B — Repeat Login (Reuses Existing Records)
  // ===================================================================
  describe('Test B — Repeat Login', () => {
    it('should reuse existing user and shop records on second sign-in (no duplicates)', async () => {
      // First sign-in — creates records
      setMockTokenVerifier(() => ({
        uid: 'firebase_repeat_001',
        email: 'repeat.user@gmail.com',
        emailVerified: true,
        name: 'Repeat User',
      }));

      const firstRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'first_login_token' });

      expect(firstRes.status).toBe(200);
      const firstUserId = firstRes.body.data.user.id;
      const firstShopId = firstRes.body.data.shop.id;

      // Second sign-in — should reuse existing records
      setMockTokenVerifier(() => ({
        uid: 'firebase_repeat_001',
        email: 'repeat.user@gmail.com',
        emailVerified: true,
        name: 'Repeat User Updated',
      }));

      const secondRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'second_login_token' });

      expect(secondRes.status).toBe(200);
      expect(secondRes.body.data.user.id).toBe(firstUserId);
      expect(secondRes.body.data.shop.id).toBe(firstShopId);
      expect(secondRes.body.data.user.role).toBe('owner');
      expect(secondRes.body.data.accessToken).toBeDefined();
      expect(secondRes.body.data.refreshToken).toBeDefined();

      // Confirm no duplicates in database
      const userCount = await User.countDocuments({ email: 'repeat.user@gmail.com' });
      expect(userCount).toBe(1);

      const shopCount = await Shop.countDocuments({ _id: firstShopId });
      expect(shopCount).toBe(1);
    });

    it('should issue different access and refresh tokens on each sign-in', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_token_test_001',
        email: 'tokentest@gmail.com',
        emailVerified: true,
        name: 'Token Tester',
      }));

      const first = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'first_token' });

      const second = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'second_token' });

      expect(first.body.data.accessToken).not.toBe(second.body.data.accessToken);
      expect(first.body.data.refreshToken).not.toBe(second.body.data.refreshToken);
    });

    it('should authenticate pre-provisioned staff by email and link their firebaseUid', async () => {
      // Owner creates a shop and pre-provisions a staff member
      const testShop = await Shop.create({
        name: 'PreProv Opticals',
        phone: '+1-555-0100',
        email: 'contact@preprov.com',
        currency: 'USD',
      });

      await User.create({
        name: 'Invited Staff',
        email: 'staff@preprov.com',
        role: 'staff',
        shopId: testShop._id,
        isActive: true,
      });

      // Staff signs in with Google for the first time
      setMockTokenVerifier(() => ({
        uid: 'firebase_staff_new_uid',
        email: 'staff@preprov.com',
        emailVerified: true,
        name: 'Staff Via Google',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'staff_google_token' });

      expect(res.status).toBe(200);
      expect(res.body.data.user.role).toBe('staff');
      expect(res.body.data.shop.name).toBe('PreProv Opticals');

      // Verify firebaseUid was linked
      const updatedStaff = await User.findOne({ email: 'staff@preprov.com' });
      expect(updatedStaff.firebaseUid).toBe('firebase_staff_new_uid');
    });
  });

  // ===================================================================
  // TEST C — Persistent Data (Records Survive App Restart)
  // ===================================================================
  describe('Test C — Persistent Data', () => {
    it('should find existing MongoDB records after creating a new app instance (simulating restart)', async () => {
      // Register a new user via Google
      setMockTokenVerifier(() => ({
        uid: 'firebase_persist_001',
        email: 'persistent@gmail.com',
        emailVerified: true,
        name: 'Persistent User',
      }));

      const firstRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'persist_token_1' });

      expect(firstRes.status).toBe(200);
      const userId = firstRes.body.data.user.id;

      // Simulate server restart — create a new Express app instance
      const newApp = createApp();

      // Sign in again on the new app instance
      setMockTokenVerifier(() => ({
        uid: 'firebase_persist_001',
        email: 'persistent@gmail.com',
        emailVerified: true,
        name: 'Persistent User',
      }));

      const secondRes = await request(newApp)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'persist_token_2' });

      expect(secondRes.status).toBe(200);
      expect(secondRes.body.data.user.id).toBe(userId);

      // Verify MongoDB still has exactly one record
      const users = await User.countDocuments({ firebaseUid: 'firebase_persist_001' });
      expect(users).toBe(1);
    });
  });

  // ===================================================================
  // TEST D — Invalid Authentication
  // ===================================================================
  describe('Test D — Invalid Authentication', () => {
    it('should reject request with missing idToken (empty body)', async () => {
      const res = await request(app).post('/api/v1/auth/firebase').send({});
      expect(res.status).toBe(400);
      expect(res.body.success).toBe(false);
    });

    it('should reject request with short/malformed idToken', async () => {
      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'short' });
      expect(res.status).toBe(400);
      expect(res.body.success).toBe(false);
    });

    it('should reject invalid/corrupt Firebase tokens with 401', async () => {
      setMockTokenVerifier(() => {
        const err = new Error('Invalid Firebase token');
        err.code = 'auth/invalid-id-token';
        throw err;
      });

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'invalid_firebase_token_payload' });

      expect(res.status).toBe(401);
      expect(res.body.success).toBe(false);
      expect(res.body.error.code).toBe('INVALID_FIREBASE_TOKEN');
    });

    it('should reject expired Firebase tokens with 401', async () => {
      setMockTokenVerifier(() => {
        const err = new Error('Token expired');
        err.code = 'auth/id-token-expired';
        throw err;
      });

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'expired_firebase_token_payload' });

      expect(res.status).toBe(401);
      expect(res.body.success).toBe(false);
      expect(res.body.error.code).toBe('FIREBASE_TOKEN_EXPIRED');
    });

    it('should reject revoked Firebase tokens with 401', async () => {
      setMockTokenVerifier(() => {
        const err = new Error('Token revoked');
        err.code = 'auth/id-token-revoked';
        throw err;
      });

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'revoked_firebase_token_payload' });

      expect(res.status).toBe(401);
      expect(res.body.success).toBe(false);
      expect(res.body.error.code).toBe('FIREBASE_TOKEN_REVOKED');
    });

    it('should reject deactivated accounts with 403', async () => {
      // Create a deactivated user
      const shop = await Shop.create({
        name: 'Disabled Shop',
        phone: '+1-555-0200',
        email: 'disabled@shop.com',
        currency: 'USD',
      });
      await User.create({
        name: 'Disabled User',
        email: 'disabled@shop.com',
        firebaseUid: 'firebase_disabled_001',
        role: 'owner',
        shopId: shop._id,
        isActive: false,
      });

      setMockTokenVerifier(() => ({
        uid: 'firebase_disabled_001',
        email: 'disabled@shop.com',
        emailVerified: true,
        name: 'Disabled User',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'token_for_disabled_account' });

      expect(res.status).toBe(403);
      expect(res.body.success).toBe(false);
      expect(res.body.error.code).toBe('ACCOUNT_DEACTIVATED');
    });

    it('should not allow a user to access another shop by modifying client data', async () => {
      // Create shop A with owner A
      const shopA = await Shop.create({
        name: 'Shop A', phone: '+1-111-0001', email: 'a@shop.com', currency: 'USD',
      });
      await User.create({
        name: 'Owner A', email: 'a@shop.com', firebaseUid: 'uid_a',
        role: 'owner', shopId: shopA._id, isActive: true,
      });

      // Create shop B with owner B
      const shopB = await Shop.create({
        name: 'Shop B', phone: '+1-111-0002', email: 'b@shop.com', currency: 'USD',
      });
      await User.create({
        name: 'Owner B', email: 'b@shop.com', firebaseUid: 'uid_b',
        role: 'owner', shopId: shopB._id, isActive: true,
      });

      // Owner A tries to sign in — should only get Shop A
      setMockTokenVerifier(() => ({
        uid: 'uid_a', email: 'a@shop.com', emailVerified: true, name: 'Owner A',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'token_owner_a' });

      expect(res.status).toBe(200);
      expect(res.body.data.shop.name).toBe('Shop A');

      // The shopId is server-determined from user.shopId, never client-supplied
      const token = res.body.data.accessToken;
      const meRes = await request(app)
        .get('/api/v1/auth/me')
        .set('Authorization', `Bearer ${token}`);
      expect(meRes.status).toBe(200);
      expect(meRes.body.data.shop.name).toBe('Shop A');
    });

    it('should reject Firebase tokens without email (missing email claim)', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_no_email_001',
        email: '', // empty email
        emailVerified: false,
        name: 'No Email User',
      }));

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'token_without_email' });

      expect(res.status).toBe(401);
      expect(res.body.error.code).toBe('EMAIL_REQUIRED');
    });
  });

  // ===================================================================
  // TEST E — Database and Network Failures
  // ===================================================================
  describe('Test E — Duplicate Prevention & Error Safety', () => {
    it('should not create duplicate records when the same user registers twice quickly', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_race_001',
        email: 'racer@gmail.com',
        emailVerified: true,
        name: 'Race Condition User',
      }));

      // Fire both requests concurrently
      const [res1, res2] = await Promise.all([
        request(app).post('/api/v1/auth/firebase').send({ idToken: 'race_token_1' }),
        request(app).post('/api/v1/auth/firebase').send({ idToken: 'race_token_2' }),
      ]);

      // At least one should succeed
      const successCount = [res1, res2].filter(r => r.status === 200).length;
      expect(successCount).toBeGreaterThanOrEqual(1);

      // Verify no duplicates
      const userCount = await User.countDocuments({ firebaseUid: 'firebase_race_001' });
      expect(userCount).toBe(1);
    });

    it('should return safe errors when token verification fails (no partial records created)', async () => {
      setMockTokenVerifier(() => {
        throw new Error('Network timeout');
      });

      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'timeout_token_payload' });

      expect(res.status).toBe(401);
      expect(res.body.success).toBe(false);

      // Verify no user records were created
      const userCount = await User.countDocuments({});
      expect(userCount).toBe(0);
    });
  });

  // ===================================================================
  // TEST F — Full Session Lifecycle (Login → Me → Refresh → Logout)
  // ===================================================================
  describe('Test F — Full Session Lifecycle', () => {
    it('should complete: Register → Me → Refresh → Logout → Me (rejected)', async () => {
      // 1. Register via Google
      setMockTokenVerifier(() => ({
        uid: 'firebase_lifecycle_001',
        email: 'lifecycle@gmail.com',
        emailVerified: true,
        name: 'Lifecycle User',
      }));

      const registerRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'lifecycle_token' });

      expect(registerRes.status).toBe(200);
      const { accessToken, refreshToken } = registerRes.body.data;

      // 2. Access /me with the token
      const meRes = await request(app)
        .get('/api/v1/auth/me')
        .set('Authorization', `Bearer ${accessToken}`);

      expect(meRes.status).toBe(200);
      expect(meRes.body.data.user.email).toBe('lifecycle@gmail.com');
      expect(meRes.body.data.user.role).toBe('owner');
      expect(meRes.body.data.shop).toBeDefined();

      // 3. Refresh the token
      const refreshRes = await request(app)
        .post('/api/v1/auth/refresh')
        .send({ refreshToken });

      expect(refreshRes.status).toBe(200);
      expect(refreshRes.body.data.accessToken).toBeDefined();
      expect(refreshRes.body.data.refreshToken).toBeDefined();
      expect(refreshRes.body.data.refreshToken).not.toBe(refreshToken);

      // 4. Logout
      const logoutRes = await request(app)
        .post('/api/v1/auth/logout')
        .send({ refreshToken: refreshRes.body.data.refreshToken });

      expect(logoutRes.status).toBe(200);

      // 5. After logout, using the old refresh token should fail
      const failedRefresh = await request(app)
        .post('/api/v1/auth/refresh')
        .send({ refreshToken: refreshRes.body.data.refreshToken });

      expect(failedRefresh.status).toBe(401);
    });

    it('should verify session count increases with each sign-in', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_session_001',
        email: 'sessions@gmail.com',
        emailVerified: true,
        name: 'Session User',
      }));

      await request(app).post('/api/v1/auth/firebase').send({ idToken: 'session_token_1' });
      await request(app).post('/api/v1/auth/firebase').send({ idToken: 'session_token_2' });
      await request(app).post('/api/v1/auth/firebase').send({ idToken: 'session_token_3' });

      const user = await User.findOne({ firebaseUid: 'firebase_session_001' });
      const sessions = await Session.countDocuments({ userId: user._id, revokedAt: null });
      expect(sessions).toBe(3);
    });
  });
});
