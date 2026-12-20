/**
 * Normalizes phone numbers for consistent storage, deduplication, and lookup.
 * - Strips all non-digit characters.
 * - Handles international prefix (+91) for standard 10-digit Indian numbers.
 * - Handles leading 0 for 11-digit numbers.
 * @param {string|number} phone
 * @returns {string} Normalized phone number
 */
export const normalizePhoneNumber = (phone) => {
  if (!phone || (typeof phone !== 'string' && typeof phone !== 'number')) {
    return '';
  }
  const digits = String(phone).replace(/\D/g, '');
  if (!digits) return '';

  // 12-digit Indian number starting with 91: e.g. 919876543210 -> 9876543210
  if (digits.length === 12 && digits.startsWith('91')) {
    return digits.slice(2);
  }

  // 11-digit number starting with 0: e.g. 09876543210 -> 9876543210
  if (digits.length === 11 && digits.startsWith('0')) {
    return digits.slice(1);
  }

  return digits;
};

export default { normalizePhoneNumber };
