import nodemailer from 'nodemailer';
import env from '../config/env.js';
import logger from '../config/logger.js';
import { AppError } from './app-error.js';

let customMailSender = null;

/**
 * Allows injecting a mock email sender during automated tests.
 * @param {Function|null} senderFn
 */
export const setMockMailSender = (senderFn) => {
  customMailSender = senderFn;
};

export const isBrevoConfigured = () => {
  return Boolean(env.BREVO_API_KEY?.trim());
};

export const isResendConfigured = () => {
  return Boolean(env.RESEND_API_KEY?.trim());
};

export const isSmtpConfigured = () => {
  return Boolean(env.SMTP_USER?.trim() && env.SMTP_APP_PASSWORD?.trim());
};

function _parseSenderAddress(rawFrom, fallbackName = 'OptiManager') {
  const value = String(rawFrom || '').trim();
  const match = value.match(/^(.*?)<([^>]+)>$/);
  if (match) {
    return {
      name: match[1].trim() || fallbackName,
      email: match[2].trim(),
    };
  }
  return {
    name: fallbackName,
    email: value,
  };
}

async function _deliverViaBrevo({ to, name, subject, text, html }) {
  const apiKey = env.BREVO_API_KEY.replace(/\s+/g, '');
  const rawFrom = env.BREVO_FROM?.trim() || env.SMTP_USER?.trim() || '';
  const sender = _parseSenderAddress(rawFrom);

  if (!sender.email) {
    throw AppError.badRequest(
      'BREVO_FROM sender email is not configured on the server.',
      'EMAIL_DELIVERY_FAILED'
    );
  }

  let response;
  try {
    const recipient = { email: to };
    if (name?.trim()) {
      recipient.name = name.trim();
    }
    response = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: {
        'api-key': apiKey,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        sender,
        to: [recipient],
        subject,
        textContent: text,
        htmlContent: html,
      }),
      signal: AbortSignal.timeout(10000),
    });
  } catch (err) {
    logger.error({ to, err: err.message }, 'Brevo API request failed or timed out.');
    throw new AppError(
      `Email service request failed or timed out: ${err.message}`,
      504,
      'EMAIL_DELIVERY_TIMEOUT'
    );
  }

  if (!response.ok) {
    let message = `Brevo email delivery failed (${response.status}).`;
    try {
      const payload = await response.json();
      if (payload?.message) {
        message = payload.message;
      }
    } catch (_) {
      // Preserve default message
    }
    logger.error({ to, status: response.status, message }, 'Brevo API rejected email delivery.');
    throw new AppError(message, response.status >= 400 && response.status < 500 ? 400 : 502, 'EMAIL_DELIVERY_FAILED');
  }

  return { delivered: true, mode: 'brevo' };
}

async function _deliverViaResend({ to, subject, text, html }) {
  const apiKey = env.RESEND_API_KEY.replace(/\s+/g, '');
  const from = env.RESEND_FROM?.trim() || 'OptiManager <onboarding@resend.dev>';

  let response;
  try {
    response = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from,
        to: [to],
        subject,
        text,
        html,
      }),
      signal: AbortSignal.timeout(10000),
    });
  } catch (err) {
    logger.error({ to, err: err.message }, 'Resend API request failed or timed out.');
    throw new AppError(
      `Email service request failed or timed out: ${err.message}`,
      504,
      'EMAIL_DELIVERY_TIMEOUT'
    );
  }

  if (!response.ok) {
    let message = `Resend email delivery failed (${response.status}).`;
    try {
      const payload = await response.json();
      if (payload?.message) {
        message = payload.message;
      }
    } catch (_) {
      // Preserve default message
    }
    logger.error({ to, status: response.status, message }, 'Resend API rejected email delivery.');
    throw new AppError(message, response.status >= 400 && response.status < 500 ? 400 : 502, 'EMAIL_DELIVERY_FAILED');
  }

  return { delivered: true, mode: 'resend' };
}

async function _deliverEmail({
  to,
  name,
  otp,
  expiresInMinutes,
  subject,
  text,
  html,
  logContextLabel,
  extraMockPayload = {},
}) {
  if (customMailSender) {
    await customMailSender({ to, name, otp, expiresInMinutes, ...extraMockPayload });
    return { delivered: true, mode: 'mock' };
  }

  if (isBrevoConfigured()) {
    return _deliverViaBrevo({ to, name, subject, text, html });
  }

  if (isResendConfigured()) {
    return _deliverViaResend({ to, subject, text, html });
  }

  if (!isSmtpConfigured()) {
    logger.warn(
      { to, mode: env.NODE_ENV },
      `Email delivery (BREVO_API_KEY, RESEND_API_KEY, or Gmail SMTP) is not configured. ${logContextLabel} OTP could not be emailed.`
    );
    if (env.NODE_ENV === 'development') {
      logger.info(
        { to, devOtp: otp },
        `[DEV ONLY] ${logContextLabel} OTP generated (configure BREVO_API_KEY, RESEND_API_KEY, or Gmail SMTP in backend/.env to send real emails).`
      );
    }
    return { delivered: false, mode: 'unconfigured' };
  }

  const host = env.SMTP_HOST?.trim() || 'smtp.gmail.com';
  const port = Number(env.SMTP_PORT || 465);
  const secure = port === 465;

  const transporter = nodemailer.createTransport({
    host,
    port,
    secure,
    auth: {
      user: env.SMTP_USER.trim(),
      pass: env.SMTP_APP_PASSWORD.trim(),
    },
  });

  const fromAddress = env.SMTP_FROM?.trim() || `OptiManager Security <${env.SMTP_USER.trim()}>`;

  await transporter.sendMail({
    from: fromAddress,
    to,
    subject,
    text,
    html,
  });

  return { delivered: true, mode: 'smtp' };
}

/**
 * Sends a 6-digit password reset OTP email using free Gmail SMTP (or configured SMTP).
 *
 * @param {object} params
 * @param {string} params.to
 * @param {string} params.name
 * @param {string} params.otp
 * @param {number} [params.expiresInMinutes=10]
 * @returns {Promise<{delivered: boolean, mode: string}>}
 */
export const sendPasswordResetEmail = async ({
  to,
  name,
  otp,
  expiresInMinutes = 10,
}) => {
  const safeName = name || 'Shop Owner';

  const html = `
    <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; background: #f8fafc; border-radius: 12px;">
      <div style="background: #ffffff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 28px;">
        <h2 style="margin: 0 0 8px; color: #0f172a; font-size: 20px;">OptiManager Password Reset</h2>
        <p style="margin: 0 0 18px; color: #475569; font-size: 14px; line-height: 1.5;">
          Hi ${safeName},<br/>
          Use the verification code below to reset your OptiManager account password. This code expires in <strong>${expiresInMinutes} minutes</strong>.
        </p>
        <div style="background: #f1f5f9; border: 1px dashed #94a3b8; border-radius: 10px; padding: 16px; text-align: center; margin: 20px 0;">
          <span style="font-size: 28px; font-weight: 700; letter-spacing: 6px; color: #0f172a;">${otp}</span>
        </div>
        <p style="margin: 0; color: #64748b; font-size: 12px; line-height: 1.5;">
          If you did not request a password reset, you can safely ignore this email. Your existing password will remain unchanged.
        </p>
      </div>
    </div>
  `;

  return _deliverEmail({
    to,
    name,
    otp,
    expiresInMinutes,
    subject: `${otp} is your OptiManager password reset code`,
    text: `Hi ${safeName},\n\nYour OptiManager password reset code is: ${otp}\n\nThis code expires in ${expiresInMinutes} minutes. If you did not request this, please ignore this email.`,
    html,
    logContextLabel: 'Password reset',
  });
};

/**
 * Sends a 6-digit email verification OTP to a prospective Staff/Manager email address.
 *
 * @param {object} params
 * @param {string} params.to
 * @param {string} [params.name]
 * @param {string} [params.shopName]
 * @param {string} params.otp
 * @param {number} [params.expiresInMinutes=10]
 * @returns {Promise<{delivered: boolean, mode: string}>}
 */
export const sendStaffVerificationEmail = async ({
  to,
  name,
  shopName,
  otp,
  expiresInMinutes = 10,
}) => {
  const safeName = name?.trim() || 'Team Member';
  const safeShop = shopName?.trim() || 'your optical shop';

  const html = `
    <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; background: #f8fafc; border-radius: 12px;">
      <div style="background: #ffffff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 28px;">
        <h2 style="margin: 0 0 8px; color: #0f172a; font-size: 20px;">Verify Your Staff Email</h2>
        <p style="margin: 0 0 18px; color: #475569; font-size: 14px; line-height: 1.5;">
          Hi ${safeName},<br/>
          You are being added to <strong>${safeShop}</strong> on OptiManager. Share this 6-digit verification code with your Shop Owner/Manager to confirm your email address. Valid for <strong>${expiresInMinutes} minutes</strong>.
        </p>
        <div style="background: #f1f5f9; border: 1px dashed #94a3b8; border-radius: 10px; padding: 16px; text-align: center; margin: 20px 0;">
          <span style="font-size: 28px; font-weight: 700; letter-spacing: 6px; color: #0f172a;">${otp}</span>
        </div>
        <p style="margin: 0; color: #64748b; font-size: 12px; line-height: 1.5;">
          If you were not expecting an invite from ${safeShop}, you can ignore this email.
        </p>
      </div>
    </div>
  `;

  return _deliverEmail({
    to,
    name: safeName,
    otp,
    expiresInMinutes,
    subject: `${otp} is your OptiManager staff email verification code`,
    text: `Hi ${safeName},\n\nYour OptiManager email verification code for ${safeShop} is: ${otp}\n\nShare this code with your Shop Owner/Manager. It expires in ${expiresInMinutes} minutes.`,
    html,
    logContextLabel: 'Staff verification',
    extraMockPayload: { type: 'staff_verification', shopName: safeShop },
  });
};
