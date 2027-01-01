import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {
  EXPECTED_LOCAL_API_ORIGIN,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';

const DEV_ENV_PATH = path.resolve(process.cwd(), '.env.development.local');
const TIMEOUT_MS = 5000;

function loadLocalEnv() {
  if (!fs.existsSync(DEV_ENV_PATH)) {
    throw new Error('Missing .env.development.local (run `npm run env:local`).');
  }
  const map = new Map();
  for (const line of fs.readFileSync(DEV_ENV_PATH, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq === -1) continue;
    map.set(trimmed.slice(0, eq).trim(), trimmed.slice(eq + 1).trim());
  }
  return Object.fromEntries(map.entries());
}

function assert(condition, message) {
  if (!condition) {
    throw new Error(`ASSERTION FAILED: ${message}`);
  }
}

async function req(url, opts = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const res = await fetch(url, { ...opts, redirect: 'manual', signal: controller.signal });
    const text = await res.text();
    let json = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch {
      json = null;
    }
    return { status: res.status, ok: res.ok, json };
  } finally {
    clearTimeout(timer);
  }
}

function authHeaders(apiKey, bearer) {
  const h = { apikey: apiKey, 'Content-Type': 'application/json' };
  if (bearer) h.Authorization = `Bearer ${bearer}`;
  else if (apiKey.split('.').length === 3) h.Authorization = `Bearer ${apiKey}`;
  return h;
}

async function main() {
  const envObj = loadLocalEnv();
  const validation = validateServerEnvObject(envObj, { nodeEnv: 'development' });
  assert(
    validation.ok &&
      validation.value.target === 'local' &&
      validation.value.url === EXPECTED_LOCAL_API_ORIGIN,
    `Refusing invalid/non-local Supabase target: ${validation.ok ? 'origin mismatch' : validation.error}`,
  );

  const { url: baseUrl, publishableKey: pubKey, secretKey: secKey } = validation.value;
  const runId = `${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
  const password = crypto.randomBytes(18).toString('base64url');
  const userAEmail = `sec-a-${runId}@example.invalid`;
  const userBEmail = `sec-b-${runId}@example.invalid`;
  const userAName = `seca${runId.slice(-8)}`;
  const userBName = `secb${runId.slice(-8)}`;
  const expectedAvatar = 'https://example.com/a.webp';
  const createdUserIds = [];
  let testError = null;
  let cleanupFailed = false;
  let deletedCount = 0;

  const adminHdr = authHeaders(secKey);
  try {
    const createA = await req(`${baseUrl}/auth/v1/admin/users`, {
      method: 'POST',
      headers: adminHdr,
      body: JSON.stringify({ email: userAEmail, password, email_confirm: true }),
    });
    assert(createA.ok && createA.json?.id, `Create user A failed (HTTP ${createA.status})`);
    const userAId = createA.json.id;
    createdUserIds.push(userAId);

    const createB = await req(`${baseUrl}/auth/v1/admin/users`, {
      method: 'POST',
      headers: adminHdr,
      body: JSON.stringify({ email: userBEmail, password, email_confirm: true }),
    });
    assert(createB.ok && createB.json?.id, `Create user B failed (HTTP ${createB.status})`);
    const userBId = createB.json.id;
    createdUserIds.push(userBId);

    const profIns = await req(`${baseUrl}/rest/v1/profiles`, {
      method: 'POST',
      headers: { ...adminHdr, Prefer: 'return=minimal' },
      body: JSON.stringify([
        { id: userAId, username: userAName },
        { id: userBId, username: userBName },
      ]),
    });
    assert(profIns.ok, `Seed profiles failed (HTTP ${profIns.status})`);

    const loginA = await req(`${baseUrl}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: authHeaders(pubKey),
      body: JSON.stringify({ email: userAEmail, password }),
    });
    assert(loginA.ok && loginA.json?.access_token, `Login user A failed (HTTP ${loginA.status})`);
    const hdrA = authHeaders(pubKey, loginA.json.access_token);

    const loginB = await req(`${baseUrl}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: authHeaders(pubKey),
      body: JSON.stringify({ email: userBEmail, password }),
    });
    assert(loginB.ok && loginB.json?.access_token, `Login user B failed (HTTP ${loginB.status})`);
    const hdrB = authHeaders(pubKey, loginB.json.access_token);

    // --- Anonymous checks ---
    const anonProf = await req(`${baseUrl}/rest/v1/profiles?select=id,username`, {
      headers: authHeaders(pubKey),
    });
    assert(
      anonProf.status === 401 || anonProf.status === 403,
      `Anon profiles read expected 401/403, got ${anonProf.status}`,
    );
    console.log('PASS [anon]: profiles SELECT denied');

    const anonColls = await req(`${baseUrl}/rest/v1/collections?select=slug`, {
      headers: authHeaders(pubKey),
    });
    assert(
      anonColls.ok && Array.isArray(anonColls.json) && anonColls.json.length === 5,
      'Anon should read 5 collections',
    );
    console.log('PASS [anon]: 5 public collections readable');

    const anonMeta = await req(`${baseUrl}/rest/v1/aliens?select=metadata`, {
      headers: authHeaders(pubKey),
    });
    assert(
      anonMeta.status === 401 || anonMeta.status === 403,
      `Anon metadata read expected 401/403, got ${anonMeta.status}`,
    );
    console.log('PASS [anon]: aliens.metadata denied');

    const anonWrite = await req(`${baseUrl}/rest/v1/species`, {
      method: 'POST',
      headers: authHeaders(pubKey),
      body: JSON.stringify({ slug: `hack-${runId}`, name: 'Hack' }),
    });
    assert(
      anonWrite.status === 401 || anonWrite.status === 403,
      `Anon species INSERT expected 401/403, got ${anonWrite.status}`,
    );
    console.log('PASS [anon]: species INSERT denied');

    // --- Authenticated User A checks ---
    const aOwn = await req(`${baseUrl}/rest/v1/profiles?select=id,username`, { headers: hdrA });
    assert(
      aOwn.ok && aOwn.json?.length === 1 && aOwn.json[0].id === userAId,
      'User A must see ONLY own profile',
    );
    console.log('PASS [User A]: reads only own profile (exact ID match)');

    const aReadB = await req(`${baseUrl}/rest/v1/profiles?select=id&id=eq.${userBId}`, {
      headers: hdrA,
    });
    assert(aReadB.ok && aReadB.json?.length === 0, 'User A must see 0 rows for User B');
    console.log('PASS [User A]: cannot read User B profile (0 rows)');

    const newAName = `upd${runId.slice(-8)}`;
    const aUpd = await req(`${baseUrl}/rest/v1/profiles?id=eq.${userAId}`, {
      method: 'PATCH',
      headers: { ...hdrA, Prefer: 'return=representation' },
      body: JSON.stringify({ username: newAName, avatar_url: expectedAvatar }),
    });
    assert(
      aUpd.ok &&
        aUpd.json?.length === 1 &&
        aUpd.json[0].username === newAName &&
        aUpd.json[0].avatar_url === expectedAvatar,
      'User A own update failed (username or avatar_url mismatch)',
    );
    console.log('PASS [User A]: updated own username and avatar_url (both verified)');

    const aUpdB = await req(`${baseUrl}/rest/v1/profiles?id=eq.${userBId}`, {
      method: 'PATCH',
      headers: { ...hdrA, Prefer: 'return=representation' },
      body: JSON.stringify({ username: `hack${runId.slice(-6)}` }),
    });
    assert(aUpdB.ok && aUpdB.json?.length === 0, 'User A update on User B must affect 0 rows');
    console.log('PASS [User A]: cannot update User B profile (0 rows)');

    const aUpdId = await req(`${baseUrl}/rest/v1/profiles?id=eq.${userAId}`, {
      method: 'PATCH',
      headers: hdrA,
      body: JSON.stringify({ id: userBId }),
    });
    assert(
      aUpdId.status === 401 || aUpdId.status === 403,
      `User A protected id update expected 401/403, got ${aUpdId.status}`,
    );
    console.log('PASS [User A]: protected profile id update denied');

    const aIns = await req(`${baseUrl}/rest/v1/profiles`, {
      method: 'POST',
      headers: hdrA,
      body: JSON.stringify({ id: userAId, username: 'directins' }),
    });
    assert(
      aIns.status === 401 || aIns.status === 403,
      `User A direct INSERT expected 401/403, got ${aIns.status}`,
    );
    console.log('PASS [User A]: direct profile INSERT denied');

    const aDel = await req(`${baseUrl}/rest/v1/profiles?id=eq.${userAId}`, {
      method: 'DELETE',
      headers: hdrA,
    });
    assert(
      aDel.status === 401 || aDel.status === 403,
      `User A direct DELETE expected 401/403, got ${aDel.status}`,
    );
    console.log('PASS [User A]: direct profile DELETE denied');

    const aPriv = await req(`${baseUrl}/rest/v1/daily_challenges?select=id`, {
      headers: { ...hdrA, 'Accept-Profile': 'private' },
    });
    assert(
      aPriv.status === 406 || aPriv.status === 404,
      `User A private schema expected 406/404, got ${aPriv.status}`,
    );
    console.log(`PASS [User A]: private schema denied (HTTP ${aPriv.status})`);

    const aMeta = await req(`${baseUrl}/rest/v1/aliens?select=metadata`, { headers: hdrA });
    assert(
      aMeta.status === 401 || aMeta.status === 403,
      `User A metadata expected 401/403, got ${aMeta.status}`,
    );
    console.log('PASS [User A]: aliens.metadata denied');

    const bOwn = await req(`${baseUrl}/rest/v1/profiles?select=id,username`, { headers: hdrB });
    assert(
      bOwn.ok &&
        bOwn.json?.length === 1 &&
        bOwn.json[0].id === userBId &&
        bOwn.json[0].username === userBName,
      'User B profile was unexpectedly modified',
    );
    console.log('PASS [User B]: unaffected, reads own expected profile');

    console.log('All local PostgREST authenticated security checks PASSED');
  } catch (err) {
    testError = err;
  } finally {
    for (const id of createdUserIds) {
      try {
        const delRes = await req(`${baseUrl}/auth/v1/admin/users/${id}`, {
          method: 'DELETE',
          headers: adminHdr,
        });
        if (!delRes.ok) {
          console.error(`CLEANUP ERROR: DELETE user ${id} returned HTTP ${delRes.status}`);
          cleanupFailed = true;
          continue;
        }
        const verifyUser = await req(`${baseUrl}/auth/v1/admin/users/${id}`, {
          method: 'GET',
          headers: adminHdr,
        });
        if (verifyUser.status !== 404) {
          console.error(
            `CLEANUP ERROR: User ${id} still exists after DELETE (HTTP ${verifyUser.status})`,
          );
          cleanupFailed = true;
          continue;
        }
        const verifyProf = await req(`${baseUrl}/rest/v1/profiles?select=id&id=eq.${id}`, {
          method: 'GET',
          headers: adminHdr,
        });
        if (!verifyProf.ok || !Array.isArray(verifyProf.json) || verifyProf.json.length !== 0) {
          console.error(`CLEANUP ERROR: Profile for ${id} did not cascade delete`);
          cleanupFailed = true;
          continue;
        }
        deletedCount += 1;
      } catch (err) {
        console.error(`CLEANUP ERROR: Exception deleting user ${id}: ${err.message}`);
        cleanupFailed = true;
      }
    }
    const remaining = createdUserIds.length - deletedCount;
    console.log(
      `Cleanup verified: created=${createdUserIds.length} deleted=${deletedCount} remaining=${remaining}`,
    );
  }

  if (testError) {
    console.error(testError.message);
    process.exit(1);
  }
  if (cleanupFailed) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
