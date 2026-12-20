/**
 * Verifies Google OAuth 2.0 idToken, accessToken, or authorization code at the Cloudflare Edge.
 */
export async function verifyGoogleTokenAtEdge({ idToken, accessToken, code, redirectUri }, env) {
  let resolvedIdToken = (idToken || '').trim();
  let resolvedAccessToken = (accessToken || '').trim();

  if (!resolvedIdToken && !resolvedAccessToken && code) {
    if (!env.GOOGLE_CLIENT_ID || !env.GOOGLE_CLIENT_SECRET) {
      throw {
        status: 500,
        code: 'GOOGLE_OAUTH_NOT_CONFIGURED',
        message: 'GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET must be configured for code exchange.',
      };
    }

    const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        code: code.trim(),
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        redirect_uri: redirectUri || 'postmessage',
        grant_type: 'authorization_code',
      }),
    });

    const tokenData = await tokenRes.json().catch(() => ({}));
    if (!tokenRes.ok) {
      throw {
        status: 401,
        code: 'INVALID_GOOGLE_TOKEN',
        message: 'Failed to exchange Google authorization code.',
      };
    }
    resolvedIdToken = tokenData.id_token || '';
    resolvedAccessToken = tokenData.access_token || '';
  }

  if (resolvedIdToken) {
    const res = await fetch(
      `https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(resolvedIdToken)}`
    );
    const payload = await res.json().catch(() => ({}));

    if (!res.ok || !payload.sub) {
      throw {
        status: 401,
        code: 'INVALID_GOOGLE_TOKEN',
        message: 'Invalid or expired Google ID token.',
      };
    }

    if (env.GOOGLE_CLIENT_ID && payload.aud !== env.GOOGLE_CLIENT_ID) {
      throw {
        status: 401,
        code: 'INVALID_GOOGLE_TOKEN',
        message: 'Google token audience mismatch.',
      };
    }

    const verified = payload.email_verified === true || payload.email_verified === 'true';
    if (!payload.email || !verified) {
      throw {
        status: 401,
        code: 'EMAIL_NOT_VERIFIED',
        message: 'Your Google account must have a verified email address.',
      };
    }

    return {
      googleId: payload.sub,
      email: payload.email.toLowerCase().trim(),
      name: (payload.name || payload.email.split('@')[0]).trim(),
      photoUrl: payload.picture || '',
    };
  }

  if (resolvedAccessToken) {
    const res = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
      headers: { Authorization: `Bearer ${resolvedAccessToken}` },
    });
    const profile = await res.json().catch(() => ({}));

    if (!res.ok || !profile.sub) {
      throw {
        status: 401,
        code: 'INVALID_GOOGLE_TOKEN',
        message: 'Invalid or expired Google access token.',
      };
    }

    const verified = profile.email_verified === true || profile.email_verified === 'true';
    if (!profile.email || !verified) {
      throw {
        status: 401,
        code: 'EMAIL_NOT_VERIFIED',
        message: 'Your Google account must have a verified email address.',
      };
    }

    return {
      googleId: profile.sub,
      email: profile.email.toLowerCase().trim(),
      name: (profile.name || profile.email.split('@')[0]).trim(),
      photoUrl: profile.picture || '',
    };
  }

  throw {
    status: 400,
    code: 'GOOGLE_TOKEN_MISSING',
    message: 'A Google idToken, accessToken, or authorization code is required.',
  };
}
