export const GUEST_COOKIE_VERSION: string;
export const GUEST_COOKIE_BASE_NAME: string;
export const GUEST_COOKIE_HOST_NAME: string;
export const GUEST_TOKEN_BYTES: number;
export const GUEST_SIGNATURE_BYTES: number;
export const GUEST_SECRET_MIN_BYTES: number;
export const GUEST_COOKIE_MAX_LENGTH: number;
export const GUEST_LIFETIME_SECONDS: number;

export function decodeSigningSecret(
  rawSecret: unknown,
): { ok: true; value: Buffer } | { ok: false; error: string };

export function validateGuestSecrets(
  currentRaw: unknown,
  previousRaw?: unknown,
): { ok: true; value: { current: Buffer; previous: Buffer | null } } | { ok: false; error: string };

export function generateGuestToken(): string;
export function hashGuestToken(token: string): string;
export function signGuestCookieValue(token: string, secretBuf: Buffer): string;
export function verifyGuestCookieValue(
  rawCookie: unknown,
  currentSecretBuf: Buffer,
  previousSecretBuf?: Buffer | null,
):
  | { ok: true; token: string; tokenHash: string; usedPreviousKey: boolean }
  | { ok: false; reason: string };

export function buildGuestCookieAttributes(
  expiresAt: Date,
  isSecure: boolean,
): {
  name: string;
  httpOnly: true;
  sameSite: 'lax';
  path: '/';
  secure: boolean;
  expires: Date;
};
