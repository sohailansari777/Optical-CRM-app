import {
  generateSixDigitOtp,
  hashPassword,
  randomHex,
  sha256Hex,
  signJwt,
  verifyJwt,
  verifyPassword,
} from './crypto.js';
import { verifyGoogleTokenAtEdge } from './google.js';
import { verifyEdgeTurnstile } from './turnstile.js';

function corsHeaders(request, env) {
  const origin = request.headers.get('Origin') || '*';
  const allowed = (env.CORS_ORIGINS || '*').split(',').map((s) => s.trim());
  const allowOrigin = allowed.includes('*') || allowed.includes(origin) ? origin : allowed[0] || '*';
  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, cf-turnstile-response',
    'Access-Control-Max-Age': '86400',
  };
}

function jsonResponse(request, env, status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      ...corsHeaders(request, env),
    },
  });
}

function success(request, env, status, data, message = 'Success') {
  return jsonResponse(request, env, status, { success: true, message, data });
}

function failure(request, env, status, code, message) {
  return jsonResponse(request, env, status, {
    success: false,
    error: { code, message },
  });
}

async function issueD1Session(db, env, user, shop) {
  const accessMinutes = Number(env.ACCESS_TOKEN_MINUTES || 15);
  const refreshDays = Number(env.REFRESH_TOKEN_DAYS || 7);
  const secret = env.JWT_ACCESS_SECRET;
  if (!secret) {
    throw { status: 500, code: 'CONFIG_ERROR', message: 'JWT_ACCESS_SECRET is not set in Worker secrets.' };
  }

  const accessToken = await signJwt(
    { sub: user.id, shopId: shop.id, role: user.role },
    secret,
    accessMinutes * 60
  );
  const refreshToken = randomHex(40);
  const refreshHash = await sha256Hex(refreshToken);
  const now = new Date();
  const expiresAt = new Date(now.getTime() + refreshDays * 24 * 60 * 60 * 1000).toISOString();

  await db
    .prepare(
      'INSERT INTO sessions (id, user_id, shop_id, refresh_token_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?)'
    )
    .bind(crypto.randomUUID(), user.id, shop.id, refreshHash, expiresAt, now.toISOString())
    .run();

  return {
    accessToken,
    refreshToken,
    expiresIn: accessMinutes * 60,
    user: {
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      mobile: user.mobile || '',
      photoUrl: user.photo_url || '',
    },
    shop: {
      id: shop.id,
      name: shop.name,
      currency: shop.currency || 'INR',
      currencyCode: shop.currency || 'INR',
      currencySymbol: shop.currency_symbol || '₹',
      countryCode: 'IN',
      locale: 'en_IN',
      timezone: shop.timezone || 'Asia/Kolkata',
      phone: shop.phone || 'N/A',
      logoUrl: shop.logo_url || '',
    },
  };
}

async function handleD1Auth(request, env, pathname) {
  const db = env.DB;
  if (!db) {
    return failure(
      request,
      env,
      503,
      'D1_NOT_BOUND',
      'Neither BACKEND_API_URL nor D1 database binding (DB) is configured on this Cloudflare Worker.'
    );
  }

  const method = request.method.toUpperCase();
  let body = {};
  if (method !== 'GET' && method !== 'HEAD') {
    body = await request.json().catch(() => ({}));
  }

  const remoteIp = request.headers.get('CF-Connecting-IP') || '';
  const protectedPaths = new Set([
    '/api/v1/auth/register',
    '/api/v1/auth/login',
    '/api/v1/auth/google',
    '/api/v1/auth/forgot-password',
    '/api/v1/auth/reset-password',
  ]);

  if (protectedPaths.has(pathname)) {
    const token = body.cfTurnstileToken || request.headers.get('cf-turnstile-response');
    const ts = await verifyEdgeTurnstile(token, remoteIp, env);
    if (!ts.ok) {
      return failure(request, env, ts.status, ts.code, ts.message);
    }
  }

  try {
    if (pathname === '/api/v1/auth/register' && method === 'POST') {
      const email = (body.email || '').toLowerCase().trim();
      const fullName = (body.fullName || '').trim();
      const shopName = (body.shopName || '').trim();
      const password = body.password || '';
      const mobile = (body.mobile || '').trim();

      if (!email || !fullName || !shopName || password.length < 6) {
        return failure(request, env, 400, 'VALIDATION_ERROR', 'Full name, shop name, valid email, and password (min 6 chars) are required.');
      }

      const existing = await db.prepare('SELECT id FROM users WHERE email = ?').bind(email).first();
      if (existing) {
        return failure(request, env, 409, 'EMAIL_EXISTS', 'An account with this email address already exists.');
      }

      const now = new Date().toISOString();
      const shopId = crypto.randomUUID();
      const userId = crypto.randomUUID();
      const passwordHash = await hashPassword(password);

      await db
        .prepare('INSERT INTO shops (id, name, phone, email, created_at) VALUES (?, ?, ?, ?, ?)')
        .bind(shopId, shopName, mobile || 'N/A', email, now)
        .run();

      await db
        .prepare(
          'INSERT INTO users (id, shop_id, name, email, mobile, password_hash, role, is_active, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)'
        )
        .bind(userId, shopId, fullName, email, mobile, passwordHash, 'owner', now)
        .run();

      const user = await db.prepare('SELECT * FROM users WHERE id = ?').bind(userId).first();
      const shop = await db.prepare('SELECT * FROM shops WHERE id = ?').bind(shopId).first();
      return success(request, env, 201, await issueD1Session(db, env, user, shop), 'Account registered successfully');
    }

    if (pathname === '/api/v1/auth/login' && method === 'POST') {
      const email = (body.email || '').toLowerCase().trim();
      const password = body.password || '';
      const user = await db.prepare('SELECT * FROM users WHERE email = ?').bind(email).first();

      if (!user || !(await verifyPassword(user.password_hash, password))) {
        return failure(request, env, 401, 'INVALID_CREDENTIALS', 'Invalid email or password.');
      }
      if (!user.is_active) {
        return failure(request, env, 403, 'ACCOUNT_DEACTIVATED', 'Your account has been deactivated.');
      }
      const shop = await db.prepare('SELECT * FROM shops WHERE id = ?').bind(user.shop_id).first();
      return success(request, env, 200, await issueD1Session(db, env, user, shop), 'Login successful');
    }

    if (pathname === '/api/v1/auth/google' && method === 'POST') {
      const profile = await verifyGoogleTokenAtEdge(body, env);
      let user =
        (await db.prepare('SELECT * FROM users WHERE google_id = ?').bind(profile.googleId).first()) ||
        (await db.prepare('SELECT * FROM users WHERE email = ?').bind(profile.email).first());

      if (user) {
        if (!user.google_id) {
          await db
            .prepare('UPDATE users SET google_id = ?, photo_url = COALESCE(NULLIF(photo_url, ""), ?) WHERE id = ?')
            .bind(profile.googleId, profile.photoUrl, user.id)
            .run();
          user = await db.prepare('SELECT * FROM users WHERE id = ?').bind(user.id).first();
        }
      } else {
        const now = new Date().toISOString();
        const shopId = crypto.randomUUID();
        const userId = crypto.randomUUID();
        await db
          .prepare('INSERT INTO shops (id, name, phone, email, created_at) VALUES (?, ?, ?, ?, ?)')
          .bind(shopId, `${profile.name}'s Optical Shop`, 'N/A', profile.email, now)
          .run();
        await db
          .prepare(
            'INSERT INTO users (id, shop_id, name, email, google_id, photo_url, role, is_active, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)'
          )
          .bind(userId, shopId, profile.name, profile.email, profile.googleId, profile.photoUrl, 'owner', now)
          .run();
        user = await db.prepare('SELECT * FROM users WHERE id = ?').bind(userId).first();
      }

      if (!user.is_active) {
        return failure(request, env, 403, 'ACCOUNT_DEACTIVATED', 'Your account has been deactivated.');
      }
      const shop = await db.prepare('SELECT * FROM shops WHERE id = ?').bind(user.shop_id).first();
      return success(request, env, 200, await issueD1Session(db, env, user, shop), 'Google authentication successful');
    }

    if (pathname === '/api/v1/auth/forgot-password' && method === 'POST') {
      const email = (body.email || '').toLowerCase().trim();
      const generic = {
        message: 'If an account with that email exists, a 6-digit password reset code has been sent.',
        expiresInMinutes: 10,
      };
      const user = await db.prepare('SELECT * FROM users WHERE email = ? AND is_active = 1').bind(email).first();
      if (!user) return success(request, env, 200, generic, generic.message);

      const now = new Date();
      await db
        .prepare('UPDATE password_resets SET used_at = ? WHERE email = ? AND used_at IS NULL')
        .bind(now.toISOString(), email)
        .run();

      const otp = generateSixDigitOtp();
      const otpHash = await sha256Hex(`${email}:${otp}`);
      const expiresAt = new Date(now.getTime() + 10 * 60 * 1000).toISOString();

      await db
        .prepare(
          'INSERT INTO password_resets (id, user_id, email, otp_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?)'
        )
        .bind(crypto.randomUUID(), user.id, email, otpHash, expiresAt, now.toISOString())
        .run();

      // Optional: dispatch email via configured HTTP SMTP/email relay if set in Worker secrets
      if (env.RESEND_API_KEY) {
        await fetch('https://api.resend.com/emails', {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${env.RESEND_API_KEY}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            from: env.SMTP_FROM || 'OptiManager <onboarding@resend.dev>',
            to: [email],
            subject: `${otp} is your OptiManager password reset code`,
            text: `Your OptiManager password reset code is: ${otp}. It expires in 10 minutes.`,
          }),
        });
      }

      return success(request, env, 200, generic, generic.message);
    }

    if (pathname === '/api/v1/auth/reset-password' && method === 'POST') {
      const email = (body.email || '').toLowerCase().trim();
      const otp = (body.otp || '').trim();
      const newPassword = body.newPassword || '';

      if (newPassword.length < 6 || !/^\d{6}$/.test(otp)) {
        return failure(request, env, 400, 'VALIDATION_ERROR', 'Valid 6-digit OTP and password (min 6 chars) are required.');
      }

      const record = await db
        .prepare(
          'SELECT * FROM password_resets WHERE email = ? AND used_at IS NULL AND expires_at > ? ORDER BY created_at DESC LIMIT 1'
        )
        .bind(email, new Date().toISOString())
        .first();

      if (!record || record.attempts >= 5) {
        return failure(request, env, 400, 'INVALID_RESET_OTP', 'Invalid or expired verification code.');
      }

      const candidateHash = await sha256Hex(`${email}:${otp}`);
      if (candidateHash !== record.otp_hash) {
        await db
          .prepare('UPDATE password_resets SET attempts = attempts + 1 WHERE id = ?')
          .bind(record.id)
          .run();
        return failure(request, env, 400, 'INVALID_RESET_OTP', 'Invalid or expired verification code.');
      }

      const newHash = await hashPassword(newPassword);
      const now = new Date().toISOString();
      await db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').bind(newHash, record.user_id).run();
      await db.prepare('UPDATE password_resets SET used_at = ? WHERE id = ?').bind(now, record.id).run();
      await db
        .prepare('UPDATE sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL')
        .bind(now, record.user_id)
        .run();

      return success(
        request,
        env,
        200,
        { message: 'Password has been reset successfully. You can now sign in with your new password.' },
        'Password reset successful'
      );
    }

    if (pathname === '/api/v1/auth/refresh' && method === 'POST') {
      const refreshToken = body.refreshToken || '';
      const tokenHash = await sha256Hex(refreshToken);
      const session = await db
        .prepare('SELECT * FROM sessions WHERE refresh_token_hash = ?')
        .bind(tokenHash)
        .first();

      if (!session || session.revoked_at || session.expires_at <= new Date().toISOString()) {
        return failure(request, env, 401, 'INVALID_REFRESH_TOKEN', 'Invalid or expired refresh token.');
      }

      const user = await db.prepare('SELECT * FROM users WHERE id = ?').bind(session.user_id).first();
      if (!user || !user.is_active) {
        return failure(request, env, 403, 'ACCOUNT_DEACTIVATED', 'User account is deactivated.');
      }

      const accessMinutes = Number(env.ACCESS_TOKEN_MINUTES || 15);
      const refreshDays = Number(env.REFRESH_TOKEN_DAYS || 7);
      const newAccessToken = await signJwt(
        { sub: user.id, shopId: user.shop_id, role: user.role },
        env.JWT_ACCESS_SECRET,
        accessMinutes * 60
      );
      const newRefreshToken = randomHex(40);
      const newRefreshHash = await sha256Hex(newRefreshToken);
      const now = new Date();
      const expiresAt = new Date(now.getTime() + refreshDays * 24 * 60 * 60 * 1000).toISOString();

      await db.prepare('UPDATE sessions SET revoked_at = ? WHERE id = ?').bind(now.toISOString(), session.id).run();
      await db
        .prepare(
          'INSERT INTO sessions (id, user_id, shop_id, refresh_token_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?)'
        )
        .bind(crypto.randomUUID(), user.id, user.shop_id, newRefreshHash, expiresAt, now.toISOString())
        .run();

      return success(request, env, 200, {
        accessToken: newAccessToken,
        refreshToken: newRefreshToken,
        expiresIn: accessMinutes * 60,
      });
    }

    if (pathname === '/api/v1/auth/me' && method === 'GET') {
      const authHeader = request.headers.get('Authorization') || '';
      if (!authHeader.startsWith('Bearer ')) {
        return failure(request, env, 401, 'TOKEN_MISSING', 'Authorization Bearer token is required.');
      }
      const decoded = await verifyJwt(authHeader.slice(7), env.JWT_ACCESS_SECRET);
      const user = await db.prepare('SELECT * FROM users WHERE id = ?').bind(decoded.sub).first();
      if (!user) return failure(request, env, 404, 'USER_NOT_FOUND', 'User not found.');
      const shop = await db.prepare('SELECT * FROM shops WHERE id = ?').bind(user.shop_id).first();
      return success(request, env, 200, {
        user: {
          id: user.id,
          name: user.name,
          email: user.email,
          role: user.role,
          mobile: user.mobile || '',
          photoUrl: user.photo_url || '',
        },
        shop: shop
          ? {
              id: shop.id,
              name: shop.name,
              phone: shop.phone,
              email: shop.email,
              currency: shop.currency,
              currencyCode: shop.currency,
              currencySymbol: shop.currency_symbol,
              logoUrl: shop.logo_url || '',
              timezone: shop.timezone,
            }
          : null,
      });
    }

    return failure(request, env, 404, 'NOT_FOUND', `Route ${pathname} not found.`);
  } catch (err) {
    const status = err?.status || 500;
    const code = err?.code || 'INTERNAL_ERROR';
    const message = err?.message || 'Unexpected Cloudflare Worker error.';
    return failure(request, env, status, code, message);
  }
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(request, env) });
    }

    const url = new URL(request.url);
    if (url.pathname === '/api/v1/health') {
      return success(request, env, 200, {
        status: 'UP',
        runtime: 'cloudflare-workers',
        mode: env.BACKEND_API_URL ? 'edge-proxy' : 'd1-standalone',
        timestamp: new Date().toISOString(),
      });
    }

    // Mode 1: Edge Gateway + Turnstile Verification + Backend Proxy (keeps MongoDB & Gmail SMTP synced)
    const backendUrl = (env.BACKEND_API_URL || '').trim().replace(/\/+$/, '');
    if (backendUrl) {
      const protectedAuthRoutes = new Set([
        '/api/v1/auth/register',
        '/api/v1/auth/login',
        '/api/v1/auth/google',
        '/api/v1/auth/forgot-password',
        '/api/v1/auth/reset-password',
      ]);

      let rawBody = null;
      if (protectedAuthRoutes.has(url.pathname) && request.method === 'POST') {
        rawBody = await request.text();
        let parsed = {};
        try {
          parsed = JSON.parse(rawBody || '{}');
        } catch (_) {}

        const token = parsed.cfTurnstileToken || request.headers.get('cf-turnstile-response');
        const remoteIp = request.headers.get('CF-Connecting-IP') || '';
        const ts = await verifyEdgeTurnstile(token, remoteIp, env);
        if (!ts.ok) {
          return failure(request, env, ts.status, ts.code, ts.message);
        }
      }

      const targetUrl = `${backendUrl}${url.pathname}${url.search}`;
      const headers = new Headers(request.headers);
      if (env.CLOUDFLARE_WORKER_SHARED_SECRET) {
        headers.set('x-cloudflare-worker-secret', env.CLOUDFLARE_WORKER_SHARED_SECRET);
      }

      const upstreamRes = await fetch(targetUrl, {
        method: request.method,
        headers,
        body: rawBody !== null ? rawBody : ['GET', 'HEAD'].includes(request.method) ? undefined : request.body,
      });

      const resHeaders = new Headers(upstreamRes.headers);
      const cors = corsHeaders(request, env);
      Object.entries(cors).forEach(([k, v]) => resHeaders.set(k, v));

      return new Response(upstreamRes.body, {
        status: upstreamRes.status,
        headers: resHeaders,
      });
    }

    // Mode 2: Standalone Cloudflare Workers + D1 Auth
    return handleD1Auth(request, env, url.pathname);
  },
};
