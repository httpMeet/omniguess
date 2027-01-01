import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { createGuestService } from '../src/features/guest/server/guest-service-core.mjs';
import {
  generateGuestToken,
  signGuestCookieValue,
} from '../src/features/guest/server/guest-token-core.mjs';

const secCur = randomBytes(32).toString('base64url');
const secPrev = randomBytes(32).toString('base64url');
const curBuf = Buffer.from(secCur, 'base64url');
const prevBuf = Buffer.from(secPrev, 'base64url');
const sampleUuid = '11111111-1111-4111-8111-111111111111';
const futureIso = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();

function makeHarness(initialCookie, rpcImpl, opts = {}) {
  let cookie = initialCookie;
  let setCalls = [];
  let rpcCalls = [];
  const svc = createGuestService({
    getCookie: async () => cookie,
    setCookie: async (name, value, options) => {
      cookie = value;
      setCalls.push({ name, value, options });
    },
    rpc: async (name, args) => {
      rpcCalls.push({ name, args });
      return rpcImpl(name, args);
    },
    getCurrentSecret: () => opts.currentSecret ?? secCur,
    getPreviousSecret: () => opts.previousSecret ?? secPrev,
    isSecure: () => Boolean(opts.isSecure),
  });
  return { svc, getCookie: () => cookie, setCalls, rpcCalls };
}

async function run() {
  // 1. Missing cookie
  {
    const h = makeHarness(undefined, async () => {
      throw new Error('should not call rpc');
    });
    assert.deepEqual(await h.svc.resolveGuestIdentity(), { status: 'missing' });
    assert.equal(h.setCalls.length, 0);
    console.log('PASS: missing cookie returns missing without RPC or writes');
  }

  // 2. Malformed cookie
  {
    const h = makeHarness('bad-cookie', async () => {
      throw new Error('should not call rpc');
    });
    assert.deepEqual(await h.svc.resolveGuestIdentity(), { status: 'invalid' });
    assert.equal(h.setCalls.length, 0);
    console.log('PASS: malformed cookie returns invalid without RPC');
  }

  // 3. Valid passive resolution (no cookie write / no renewal)
  {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, curBuf), async (name) => {
      assert.equal(name, 'resolve_guest_session');
      return {
        data: [{ status: 'valid', guest_session_id: sampleUuid, expires_at: futureIso }],
        error: null,
      };
    });
    const res = await h.svc.resolveGuestIdentity();
    assert.equal(res.status, 'valid');
    assert.equal(res.needsResign, false);
    assert.equal(h.setCalls.length, 0);
    console.log('PASS: valid passive resolution performs zero writes/renewals');
  }

  // 4. Expired / revoked / converted statuses
  for (const st of ['expired', 'revoked', 'converted']) {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, curBuf), async () => ({
      data: [{ status: st, guest_session_id: sampleUuid, expires_at: futureIso }],
      error: null,
    }));
    const res = await h.svc.resolveGuestIdentity();
    assert.equal(res.status, st);
  }
  console.log('PASS: expired, revoked, and converted statuses propagated');

  // 5. Database failure during resolution does NOT create guest
  {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, curBuf), async () => ({
      data: null,
      error: { message: 'db down' },
    }));
    assert.deepEqual(await h.svc.ensureGuestIdentityForGameStart(), { status: 'error' });
    assert.equal(h.setCalls.length, 0);
    assert.equal(h.rpcCalls.length, 1);
    console.log('PASS: DB failure during resolve does not mint a new guest');
  }

  // 6. Failed creation sets NO cookie
  {
    const h = makeHarness(undefined, async () => ({ data: null, error: { message: 'fail' } }));
    assert.deepEqual(await h.svc.ensureGuestIdentityForGameStart(), { status: 'error' });
    assert.equal(h.setCalls.length, 0);
    console.log('PASS: failed guest creation does not set cookie');
  }

  // 7. Malformed RPC response rejected by Zod
  {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, curBuf), async () => ({
      data: [{ status: 'valid', guest_session_id: 'not-a-uuid', expires_at: 'bad' }],
      error: null,
    }));
    assert.deepEqual(await h.svc.resolveGuestIdentity(), { status: 'error' });
    console.log('PASS: malformed RPC response rejected safely via Zod');
  }

  // 8. Previous secret rotation re-signs cookie on game start
  {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, prevBuf), async () => ({
      data: [{ status: 'valid', guest_session_id: sampleUuid, expires_at: futureIso }],
      error: null,
    }));
    const res = await h.svc.ensureGuestIdentityForGameStart();
    assert.equal(res.status, 'valid');
    assert.equal(h.setCalls.length, 1);
    console.log('PASS: previous signing key rotated and re-signed with current key');
  }

  // 9. Successful renewal updates cookie expiry
  {
    const tok = generateGuestToken();
    const h = makeHarness(signGuestCookieValue(tok, curBuf), async (name) => {
      assert.equal(name, 'renew_guest_session');
      return {
        data: [{ status: 'valid', guest_session_id: sampleUuid, expires_at: futureIso }],
        error: null,
      };
    });
    const res = await h.svc.renewGuestActivity();
    assert.equal(res.status, 'valid');
    assert.equal(h.setCalls.length, 1);
    console.log('PASS: successful renewal updates signed cookie');
  }

  // 10. Successful conversion clears cookie; failed conversion preserves cookie
  {
    const tok = generateGuestToken();
    const okH = makeHarness(signGuestCookieValue(tok, curBuf), async () => ({
      data: [{ status: 'converted', transferred_sessions: 2, skipped_conflicts: 1 }],
      error: null,
    }));
    const cRes = await okH.svc.convertGuestIdentity(sampleUuid);
    assert.deepEqual(cRes, { status: 'converted', transferredSessions: 2, skippedConflicts: 1 });
    assert.equal(okH.getCookie(), '');

    const failH = makeHarness(signGuestCookieValue(tok, curBuf), async () => ({
      data: null,
      error: { message: 'boom' },
    }));
    await assert.rejects(() => failH.svc.convertGuestIdentity(sampleUuid));
    assert.notEqual(failH.getCookie(), '');
    console.log('PASS: conversion clears cookie on success and preserves cookie on failure');
  }

  console.log('All 10 real guest service test suites PASSED');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
