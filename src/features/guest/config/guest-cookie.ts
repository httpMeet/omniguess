import {
  GUEST_COOKIE_BASE_NAME,
  GUEST_COOKIE_HOST_NAME,
  GUEST_COOKIE_MAX_LENGTH,
  GUEST_COOKIE_VERSION,
  GUEST_LIFETIME_SECONDS,
  GUEST_SECRET_MIN_BYTES,
  GUEST_SIGNATURE_BYTES,
  GUEST_TOKEN_BYTES,
  buildGuestCookieAttributes,
} from '@/features/guest/server/guest-token-core.mjs';

export {
  GUEST_COOKIE_BASE_NAME,
  GUEST_COOKIE_HOST_NAME,
  GUEST_COOKIE_MAX_LENGTH,
  GUEST_COOKIE_VERSION,
  GUEST_LIFETIME_SECONDS,
  GUEST_SECRET_MIN_BYTES,
  GUEST_SIGNATURE_BYTES,
  GUEST_TOKEN_BYTES,
};

export function getGuestCookieName(isSecure: boolean): string {
  return isSecure ? GUEST_COOKIE_HOST_NAME : GUEST_COOKIE_BASE_NAME;
}

export function getGuestCookieOptions(expiresAt: Date, isSecure: boolean) {
  const { httpOnly, sameSite, path, secure, expires } = buildGuestCookieAttributes(
    expiresAt,
    isSecure,
  );
  return { httpOnly, sameSite, path, secure, expires };
}
