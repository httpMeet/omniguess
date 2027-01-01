import { createHash, createHmac, randomBytes, timingSafeEqual } from 'node:crypto';

export const GUEST_COOKIE_VERSION = 'v1';
export const GUEST_COOKIE_BASE_NAME = 'omniguess_guest';
export const GUEST_COOKIE_HOST_NAME = '__Host-omniguess_guest';
export const GUEST_TOKEN_BYTES = 32;
export const GUEST_SIGNATURE_BYTES = 32;
export const GUEST_SECRET_MIN_BYTES = 32;
export const GUEST_COOKIE_MAX_LENGTH = 256;
export const GUEST_LIFETIME_SECONDS = 30 * 24 * 60 * 60;

const BASE64URL_RE = /^[A-Za-z0-9_-]+$/;

export function decodeSigningSecret(rawSecret) {
  if (typeof rawSecret !== 'string') {
    return { ok: false, error: 'GUEST_COOKIE_SECRET is required.' };
  }
  const trimmed = rawSecret.trim();
  if (!trimmed || !BASE64URL_RE.test(trimmed)) {
    return { ok: false, error: 'GUEST_COOKIE_SECRET must be valid Base64URL material.' };
  }
  const buf = Buffer.from(trimmed, 'base64url');
  if (buf.length < GUEST_SECRET_MIN_BYTES) {
    return {
      ok: false,
      error: `GUEST_COOKIE_SECRET must decode to at least ${GUEST_SECRET_MIN_BYTES} bytes.`,
    };
  }
  return { ok: true, value: buf };
}

export function validateGuestSecrets(currentRaw, previousRaw) {
  const cur = decodeSigningSecret(currentRaw);
  if (!cur.ok) return cur;

  if (previousRaw !== undefined && previousRaw !== null && String(previousRaw).trim() !== '') {
    const prev = decodeSigningSecret(previousRaw);
    if (!prev.ok) {
      return {
        ok: false,
        error: prev.error.replace('GUEST_COOKIE_SECRET', 'GUEST_COOKIE_PREVIOUS_SECRET'),
      };
    }
    if (cur.value.length === prev.value.length && timingSafeEqual(cur.value, prev.value)) {
      return {
        ok: false,
        error: 'GUEST_COOKIE_PREVIOUS_SECRET must differ from GUEST_COOKIE_SECRET.',
      };
    }
    return { ok: true, value: { current: cur.value, previous: prev.value } };
  }

  return { ok: true, value: { current: cur.value, previous: null } };
}

export function generateGuestToken() {
  return randomBytes(GUEST_TOKEN_BYTES).toString('base64url');
}

export function hashGuestToken(token) {
  return createHash('sha256').update(token, 'utf8').digest('hex');
}

export function signGuestCookieValue(token, secretBuf) {
  const payload = `${GUEST_COOKIE_VERSION}.${token}`;
  const sig = createHmac('sha256', secretBuf).update(payload, 'utf8').digest();
  return `${payload}.${sig.toString('base64url')}`;
}

export function verifyGuestCookieValue(rawCookie, currentSecretBuf, previousSecretBuf = null) {
  if (typeof rawCookie !== 'string' || rawCookie.length === 0) {
    return { ok: false, reason: 'empty' };
  }
  if (rawCookie.length > GUEST_COOKIE_MAX_LENGTH) {
    return { ok: false, reason: 'oversized' };
  }

  const parts = rawCookie.split('.');
  if (parts.length !== 3) {
    return { ok: false, reason: 'malformed' };
  }

  const [version, token, sigStr] = parts;
  if (version !== GUEST_COOKIE_VERSION) {
    return { ok: false, reason: 'version' };
  }
  if (!BASE64URL_RE.test(token) || !BASE64URL_RE.test(sigStr)) {
    return { ok: false, reason: 'encoding' };
  }

  const tokenBuf = Buffer.from(token, 'base64url');
  const sigBuf = Buffer.from(sigStr, 'base64url');
  if (tokenBuf.length !== GUEST_TOKEN_BYTES || sigBuf.length !== GUEST_SIGNATURE_BYTES) {
    return { ok: false, reason: 'length' };
  }

  const payload = `${version}.${token}`;
  const expectedCurrent = createHmac('sha256', currentSecretBuf).update(payload, 'utf8').digest();
  if (timingSafeEqual(sigBuf, expectedCurrent)) {
    return {
      ok: true,
      token,
      tokenHash: hashGuestToken(token),
      usedPreviousKey: false,
    };
  }

  if (previousSecretBuf) {
    const expectedPrev = createHmac('sha256', previousSecretBuf).update(payload, 'utf8').digest();
    if (timingSafeEqual(sigBuf, expectedPrev)) {
      return {
        ok: true,
        token,
        tokenHash: hashGuestToken(token),
        usedPreviousKey: true,
      };
    }
  }

  return { ok: false, reason: 'signature' };
}

export function buildGuestCookieAttributes(expiresAt, isSecure) {
  return {
    name: isSecure ? GUEST_COOKIE_HOST_NAME : GUEST_COOKIE_BASE_NAME,
    httpOnly: true,
    sameSite: 'lax',
    path: '/',
    secure: Boolean(isSecure),
    expires: expiresAt,
  };
}
