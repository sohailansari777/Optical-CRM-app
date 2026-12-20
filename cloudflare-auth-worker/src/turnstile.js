/**
 * Verifies Cloudflare Turnstile token at the edge.
 * Automatically skips if TURNSTILE_SECRET_KEY is not configured.
 */
export async function verifyEdgeTurnstile(token, remoteIp, env) {
  const secretKey = (env.TURNSTILE_SECRET_KEY || '').trim();
  if (!secretKey) {
    return { ok: true, skipped: true };
  }

  if (!token || typeof token !== 'string' || !token.trim()) {
    return {
      ok: false,
      status: 400,
      code: 'TURNSTILE_TOKEN_MISSING',
      message: 'Security verification (Cloudflare Turnstile) is required.',
    };
  }

  const formBody = new URLSearchParams({
    secret: secretKey,
    response: token.trim(),
  });
  if (remoteIp) {
    formBody.append('remoteip', remoteIp);
  }

  const verifyUrl =
    env.TURNSTILE_VERIFY_URL || 'https://challenges.cloudflare.com/turnstile/v0/siteverify';
  const res = await fetch(verifyUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: formBody,
  });

  const outcome = await res.json().catch(() => ({ success: false }));
  if (!res.ok || !outcome.success) {
    return {
      ok: false,
      status: 403,
      code: 'TURNSTILE_FAILED',
      message: 'Human verification failed. Please complete the Cloudflare Turnstile check and try again.',
    };
  }

  return { ok: true };
}
