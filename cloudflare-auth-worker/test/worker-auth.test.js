import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/index.js';
import { sha256Hex } from '../src/crypto.js';

/**
 * Lightweight in-memory Cloudflare D1 mock supporting the exact SQL statements in worker auth.
 */
function createMockD1() {
  const shops = [];
  const users = [];
  const sessions = [];
  const passwordResets = [];

  return {
    _tables: { shops, users, sessions, passwordResets },
    prepare(sql) {
      const normalized = sql.replace(/\s+/g, ' ').trim();
      return {
        bind(...args) {
          return {
            async run() {
              if (normalized.startsWith('INSERT INTO shops')) {
                const [id, name, phone, email, createdAt] = args;
                shops.push({
                  id,
                  name,
                  phone,
                  email,
                  currency: 'INR',
                  currency_symbol: '₹',
                  logo_url: '',
                  timezone: 'Asia/Kolkata',
                  created_at: createdAt,
                });
              } else if (normalized.startsWith('INSERT INTO users') && normalized.includes('password_hash')) {
                const [id, shopId, name, email, mobile, passwordHash, role, createdAt] = args;
                users.push({
                  id,
                  shop_id: shopId,
                  name,
                  email,
                  mobile,
                  google_id: null,
                  photo_url: '',
                  password_hash: passwordHash,
                  role,
                  is_active: 1,
                  created_at: createdAt,
                });
              } else if (normalized.startsWith('INSERT INTO users') && normalized.includes('google_id')) {
                const [id, shopId, name, email, googleId, photoUrl, role, createdAt] = args;
                users.push({
                  id,
                  shop_id: shopId,
                  name,
                  email,
                  mobile: '',
                  google_id: googleId,
                  photo_url: photoUrl,
                  password_hash: null,
                  role,
                  is_active: 1,
                  created_at: createdAt,
                });
              } else if (normalized.startsWith('INSERT INTO sessions')) {
                const [id, userId, shopId, refreshHash, expiresAt, createdAt] = args;
                sessions.push({
                  id,
                  user_id: userId,
                  shop_id: shopId,
                  refresh_token_hash: refreshHash,
                  expires_at: expiresAt,
                  revoked_at: null,
                  created_at: createdAt,
                });
              } else if (normalized.startsWith('INSERT INTO password_resets')) {
                const [id, userId, email, otpHash, expiresAt, createdAt] = args;
                passwordResets.push({
                  id,
                  user_id: userId,
                  email,
                  otp_hash: otpHash,
                  attempts: 0,
                  expires_at: expiresAt,
                  used_at: null,
                  created_at: createdAt,
                });
              } else if (normalized.startsWith('UPDATE password_resets SET used_at = ? WHERE email = ?')) {
                const [usedAt, email] = args;
                passwordResets.forEach((r) => {
                  if (r.email === email && !r.used_at) r.used_at = usedAt;
                });
              } else if (normalized.startsWith('UPDATE password_resets SET attempts = attempts + 1')) {
                const [id] = args;
                const rec = passwordResets.find((r) => r.id === id);
                if (rec) rec.attempts += 1;
              } else if (normalized.startsWith('UPDATE password_resets SET used_at = ? WHERE id = ?')) {
                const [usedAt, id] = args;
                const rec = passwordResets.find((r) => r.id === id);
                if (rec) rec.used_at = usedAt;
              } else if (normalized.startsWith('UPDATE users SET password_hash = ? WHERE id = ?')) {
                const [hash, id] = args;
                const u = users.find((x) => x.id === id);
                if (u) u.password_hash = hash;
              } else if (normalized.startsWith('UPDATE users SET google_id = ?')) {
                const [googleId, photoUrl, id] = args;
                const u = users.find((x) => x.id === id);
                if (u) {
                  u.google_id = googleId;
                  if (!u.photo_url) u.photo_url = photoUrl;
                }
              } else if (normalized.startsWith('UPDATE sessions SET revoked_at = ? WHERE user_id = ?')) {
                const [revokedAt, userId] = args;
                sessions.forEach((s) => {
                  if (s.user_id === userId && !s.revoked_at) s.revoked_at = revokedAt;
                });
              } else if (normalized.startsWith('UPDATE sessions SET revoked_at = ? WHERE id = ?')) {
                const [revokedAt, id] = args;
                const s = sessions.find((x) => x.id === id);
                if (s) s.revoked_at = revokedAt;
              }
              return { success: true };
            },
            async first() {
              if (normalized.startsWith('SELECT id FROM users WHERE email = ?') || normalized.startsWith('SELECT * FROM users WHERE email = ?')) {
                const [email] = args;
                return users.find((u) => u.email === email) || null;
              }
              if (normalized.startsWith('SELECT * FROM users WHERE id = ?')) {
                const [id] = args;
                return users.find((u) => u.id === id) || null;
              }
              if (normalized.startsWith('SELECT * FROM users WHERE google_id = ?')) {
                const [googleId] = args;
                return users.find((u) => u.google_id === googleId) || null;
              }
              if (normalized.startsWith('SELECT * FROM shops WHERE id = ?')) {
                const [id] = args;
                return shops.find((s) => s.id === id) || null;
              }
              if (normalized.startsWith('SELECT * FROM sessions WHERE refresh_token_hash = ?')) {
                const [hash] = args;
                return sessions.find((s) => s.refresh_token_hash === hash) || null;
              }
              if (normalized.startsWith('SELECT * FROM password_resets WHERE email = ?')) {
                const [email, nowIso] = args;
                return (
                  passwordResets
                    .filter((r) => r.email === email && !r.used_at && r.expires_at > nowIso)
                    .sort((a, b) => b.created_at.localeCompare(a.created_at))[0] || null
                );
              }
              return null;
            },
          };
        },
      };
    },
  };
}

function makeRequest(path, method = 'GET', body = null, headers = {}) {
  return new Request(`https://optimanager-auth.workers.dev${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...headers,
    },
    body: body ? JSON.stringify(body) : undefined,
  });
}

describe('Cloudflare Auth Worker (D1 + Turnstile + Google OAuth + Forgot Password)', () => {
  let env;
  let originalFetch;

  beforeEach(() => {
    originalFetch = globalThis.fetch;
    env = {
      DB: createMockD1(),
      JWT_ACCESS_SECRET: 'test_worker_jwt_secret_minimum_32_characters_long',
      ACCESS_TOKEN_MINUTES: '15',
      REFRESH_TOKEN_DAYS: '7',
      CORS_ORIGINS: '*',
    };
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
  });

  it('GET /api/v1/health returns Cloudflare Worker status', async () => {
    const res = await worker.fetch(makeRequest('/api/v1/health'), env);
    assert.equal(res.status, 200);
    const json = await res.json();
    assert.equal(json.success, true);
    assert.equal(json.data.runtime, 'cloudflare-workers');
    assert.equal(json.data.mode, 'd1-standalone');
  });

  it('Register -> Login -> /me -> Refresh works end-to-end on D1', async () => {
    const regRes = await worker.fetch(
      makeRequest('/api/v1/auth/register', 'POST', {
        fullName: 'Sohail Ahmad',
        shopName: 'EYE CON',
        email: 'sohail@eyecon.in',
        password: 'Password@123',
      }),
      env
    );
    assert.equal(regRes.status, 201);
    const regJson = await regRes.json();
    assert.equal(regJson.data.user.email, 'sohail@eyecon.in');
    assert.ok(regJson.data.accessToken);
    assert.ok(regJson.data.refreshToken);

    const meRes = await worker.fetch(
      makeRequest('/api/v1/auth/me', 'GET', null, {
        Authorization: `Bearer ${regJson.data.accessToken}`,
      }),
      env
    );
    assert.equal(meRes.status, 200);
    const meJson = await meRes.json();
    assert.equal(meJson.data.shop.name, 'EYE CON');

    const refreshRes = await worker.fetch(
      makeRequest('/api/v1/auth/refresh', 'POST', {
        refreshToken: regJson.data.refreshToken,
      }),
      env
    );
    assert.equal(refreshRes.status, 200);
    const refreshJson = await refreshRes.json();
    assert.notEqual(refreshJson.data.refreshToken, regJson.data.refreshToken);
  });

  it('Enforces Cloudflare Turnstile when TURNSTILE_SECRET_KEY is configured', async () => {
    env.TURNSTILE_SECRET_KEY = 'cf_test_secret_key';
    globalThis.fetch = async (url, init) => {
      if (String(url).includes('challenges.cloudflare.com/turnstile')) {
        const bodyStr = init.body.toString();
        const passed = bodyStr.includes('response=valid_cf_token');
        return new Response(JSON.stringify({ success: passed }), { status: 200 });
      }
      throw new Error(`Unexpected fetch: ${url}`);
    };

    const missingRes = await worker.fetch(
      makeRequest('/api/v1/auth/login', 'POST', { email: 'a@b.com', password: 'Password@123' }),
      env
    );
    assert.equal(missingRes.status, 400);
    assert.equal((await missingRes.json()).error.code, 'TURNSTILE_TOKEN_MISSING');

    const failRes = await worker.fetch(
      makeRequest('/api/v1/auth/login', 'POST', {
        email: 'a@b.com',
        password: 'Password@123',
        cfTurnstileToken: 'bad_token',
      }),
      env
    );
    assert.equal(failRes.status, 403);
    assert.equal((await failRes.json()).error.code, 'TURNSTILE_FAILED');

    const regOk = await worker.fetch(
      makeRequest('/api/v1/auth/register', 'POST', {
        fullName: 'Turnstile User',
        shopName: 'CF Optics',
        email: 'cf@optics.in',
        password: 'Password@123',
        cfTurnstileToken: 'valid_cf_token',
      }),
      env
    );
    assert.equal(regOk.status, 201);
  });

  it('Authenticates via Google OAuth (POST /api/v1/auth/google) without Firebase', async () => {
    globalThis.fetch = async (url) => {
      if (String(url).includes('oauth2.googleapis.com/tokeninfo')) {
        return new Response(
          JSON.stringify({
            sub: 'google_edge_999',
            email: 'edge.google@gmail.com',
            email_verified: 'true',
            name: 'Edge User',
            picture: 'https://example.com/pic.png',
          }),
          { status: 200 }
        );
      }
      throw new Error(`Unexpected fetch: ${url}`);
    };

    const res = await worker.fetch(
      makeRequest('/api/v1/auth/google', 'POST', { idToken: 'google_id_token_sample' }),
      env
    );
    assert.equal(res.status, 200);
    const json = await res.json();
    assert.equal(json.data.user.email, 'edge.google@gmail.com');
    assert.equal(json.data.shop.name, "Edge User's Optical Shop");
  });

  it('Forgot Password + Reset Password rotates password and revokes active sessions on D1', async () => {
    const regRes = await worker.fetch(
      makeRequest('/api/v1/auth/register', 'POST', {
        fullName: 'Reset User',
        shopName: 'Reset Optics',
        email: 'reset@optics.in',
        password: 'OldPassword@123',
      }),
      env
    );
    const regJson = await regRes.json();

    const forgotRes = await worker.fetch(
      makeRequest('/api/v1/auth/forgot-password', 'POST', { email: 'reset@optics.in' }),
      env
    );
    assert.equal(forgotRes.status, 200);

    // Replace stored OTP hash with known OTP hash for deterministic verification
    const knownOtp = '654321';
    env.DB._tables.passwordResets[0].otp_hash = await sha256Hex(`reset@optics.in:${knownOtp}`);

    const resetRes = await worker.fetch(
      makeRequest('/api/v1/auth/reset-password', 'POST', {
        email: 'reset@optics.in',
        otp: knownOtp,
        newPassword: 'NewPassword@789',
      }),
      env
    );
    assert.equal(resetRes.status, 200);

    // Old refresh token should now be rejected
    const refreshAfter = await worker.fetch(
      makeRequest('/api/v1/auth/refresh', 'POST', { refreshToken: regJson.data.refreshToken }),
      env
    );
    assert.equal(refreshAfter.status, 401);

    // Login with new password succeeds
    const loginNew = await worker.fetch(
      makeRequest('/api/v1/auth/login', 'POST', {
        email: 'reset@optics.in',
        password: 'NewPassword@789',
      }),
      env
    );
    assert.equal(loginNew.status, 200);
  });
});
