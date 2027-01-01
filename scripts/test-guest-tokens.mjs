import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import {
  GUEST_COOKIE_BASE_NAME,
  GUEST_COOKIE_HOST_NAME,
  GUEST_TOKEN_BYTES,
  buildGuestCookieAttributes,
  generateGuestToken,
  hashGuestToken,
  signGuestCookieValue,
  validateGuestSecrets,
  verifyGuestCookieValue,
} from '../src/features/guest/server/guest-token-core.mjs';

const secCur = randomBytes(32).toString('base64url');
const secPrev = randomBytes(32).toString('base64url');
const secOther = randomBytes(32).toString('base64url');

// 1. Secret validation
assert.equal(validateGuestSecrets('').ok, false);
assert.equal(validateGuestSecrets('too-short').ok, false);
assert.equal(validateGuestSecrets('!not*base64url!').ok, false);
assert.equal(validateGuestSecrets(secCur, secCur).ok, false);
const secrets = validateGuestSecrets(secCur, secPrev);
assert.equal(secrets.ok, true);
console.log('PASS: signing secret validation (missing, short, invalid, identical, valid+rotation)');

// 2. Token generation & uniqueness
const t1 = generateGuestToken();
const t2 = generateGuestToken();
assert.notEqual(t1, t2);
assert.equal(Buffer.from(t1, 'base64url').length, GUEST_TOKEN_BYTES);
console.log('PASS: random 32-byte token generation & uniqueness');

// 3. SHA-256 hex digest format
const h1 = hashGuestToken(t1);
assert.match(h1, /^[0-9a-f]{64}$/);
assert.notEqual(h1, t1);
console.log('PASS: SHA-256 hex digest format');

// 4. Sign & verify with current key
const signedCur = signGuestCookieValue(t1, secrets.value.current);
const vCur = verifyGuestCookieValue(signedCur, secrets.value.current, secrets.value.previous);
assert.equal(vCur.ok, true);
assert.equal(vCur.usedPreviousKey, false);
assert.equal(vCur.tokenHash, h1);
console.log('PASS: valid cookie sign & verify with current key');

// 5. Verify with previous key (rotation support)
const signedPrev = signGuestCookieValue(t1, secrets.value.previous);
const vPrev = verifyGuestCookieValue(signedPrev, secrets.value.current, secrets.value.previous);
assert.equal(vPrev.ok, true);
assert.equal(vPrev.usedPreviousKey, true);
assert.equal(vPrev.tokenHash, h1);
console.log('PASS: valid cookie verify with previous rotation key');

// 6. Unknown signing key rejected
const otherBuf = Buffer.from(secOther, 'base64url');
const signedOther = signGuestCookieValue(t1, otherBuf);
assert.equal(
  verifyGuestCookieValue(signedOther, secrets.value.current, secrets.value.previous).ok,
  false,
);
console.log('PASS: unknown signing key rejected');

// 7. Tampered / malformed / oversized / version / encoding rejections
const parts = signedCur.split('.');
assert.equal(verifyGuestCookieValue('', secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue('only.two', secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue(`${signedCur}.extra`, secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue(`v2.${parts[1]}.${parts[2]}`, secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue(`v1.${t2}.${parts[2]}`, secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue(`v1.${parts[1]}.bad!sig`, secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue('a'.repeat(300), secrets.value.current).ok, false);
assert.equal(verifyGuestCookieValue('v1.short.sig', secrets.value.current).ok, false);
console.log(
  'PASS: tampered, empty, malformed, extra-part, wrong-version, bad-encoding, oversized rejected',
);

// 8. Cookie attributes (HTTP local vs HTTPS hosted __Host-)
const exp = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
const localAttrs = buildGuestCookieAttributes(exp, false);
assert.equal(localAttrs.name, GUEST_COOKIE_BASE_NAME);
assert.equal(localAttrs.httpOnly, true);
assert.equal(localAttrs.sameSite, 'lax');
assert.equal(localAttrs.path, '/');
assert.equal(localAttrs.secure, false);

const hostedAttrs = buildGuestCookieAttributes(exp, true);
assert.equal(hostedAttrs.name, GUEST_COOKIE_HOST_NAME);
assert.equal(hostedAttrs.httpOnly, true);
assert.equal(hostedAttrs.sameSite, 'lax');
assert.equal(hostedAttrs.path, '/');
assert.equal(hostedAttrs.secure, true);
console.log('PASS: local HTTP and hosted HTTPS (__Host-) cookie attributes verified');
console.log('All guest token unit tests PASSED');
