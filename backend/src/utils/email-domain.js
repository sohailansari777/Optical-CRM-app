import dns from 'node:dns';
import env from '../config/env.js';
import { AppError } from './app-error.js';

const KNOWN_VALID_EMAIL_DOMAINS = new Set([
  'gmail.com',
  'googlemail.com',
  'outlook.com',
  'hotmail.com',
  'live.com',
  'yahoo.com',
  'yahoo.in',
  'icloud.com',
  'proton.me',
  'protonmail.com',
  'zoho.com',
  'rediffmail.com',
]);

let mockMxResolver = null;

/**
 * Allows injecting a mock DNS MX resolver during automated tests.
 * Passing null restores standard Node DNS lookups.
 * @param {Function|null} resolverFn
 */
export const setMockMxResolver = (resolverFn) => {
  mockMxResolver = resolverFn;
};

/**
 * Verifies that an email address belongs to a real domain configured to receive mail
 * via DNS MX records (with RFC 5321 A/AAAA fallback).
 *
 * Skipped only when running automated offline tests without a mock resolver so
 * test fixtures using synthetic domains remain fast and deterministic.
 *
 * @param {string} email
 */
export const verifyEmailDomainMx = async (email) => {
  const normalized = String(email || '').trim().toLowerCase();
  const atIndex = normalized.lastIndexOf('@');
  if (atIndex <= 0 || atIndex === normalized.length - 1) {
    throw AppError.badRequest('Please enter a valid email address.', 'INVALID_EMAIL_FORMAT');
  }

  const domain = normalized.slice(atIndex + 1);
  if (!domain.includes('.') || domain.startsWith('.') || domain.endsWith('.')) {
    throw AppError.badRequest('Please enter a valid email domain (e.g. gmail.com).', 'INVALID_EMAIL_DOMAIN');
  }

  if (env.NODE_ENV === 'test' && !mockMxResolver) {
    return { domain, verifiedByDns: false };
  }

  // Skip slow container DNS round-trip for major well-known providers (still catches typos like gmial.com)
  if (!mockMxResolver && KNOWN_VALID_EMAIL_DOMAINS.has(domain)) {
    return { domain, verifiedByDns: false, knownProvider: true };
  }

  const lookup = mockMxResolver || _defaultDnsLookup;
  try {
    const hasMailRoute = await _withTimeout(lookup(domain), 2500);
    if (!hasMailRoute) {
      throw AppError.badRequest(
        `Email domain "${domain}" cannot receive emails. Please check the spelling.`,
        'INVALID_EMAIL_DOMAIN'
      );
    }
    return { domain, verifiedByDns: true };
  } catch (err) {
    if (err instanceof AppError) throw err;
    throw AppError.badRequest(
      `Email domain "${domain}" could not be verified to receive emails. Please check the address.`,
      'INVALID_EMAIL_DOMAIN'
    );
  }
};

async function _defaultDnsLookup(domain) {
  try {
    const mxRecords = await dns.promises.resolveMx(domain);
    if (Array.isArray(mxRecords) && mxRecords.some((r) => r?.exchange)) {
      return true;
    }
  } catch (err) {
    // ENOTFOUND means domain does not exist at all; fail immediately
    if (err?.code === 'ENOTFOUND' || err?.code === 'NXDOMAIN') {
      return false;
    }
  }

  // RFC 5321 allows fallback to A/AAAA if domain lacks explicit MX records
  try {
    const aRecords = await dns.promises.resolve4(domain);
    if (Array.isArray(aRecords) && aRecords.length > 0) return true;
  } catch (_) {
    // Ignore A failure and check AAAA
  }

  try {
    const aaaaRecords = await dns.promises.resolve6(domain);
    if (Array.isArray(aaaaRecords) && aaaaRecords.length > 0) return true;
  } catch (_) {
    // Both A and AAAA failed
  }

  return false;
}

function _withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      reject(new Error('DNS lookup timed out'));
    }, ms);
    promise
      .then((val) => {
        clearTimeout(timer);
        resolve(val);
      })
      .catch((err) => {
        clearTimeout(timer);
        reject(err);
      });
  });
}

export default {
  verifyEmailDomainMx,
  setMockMxResolver,
};
