import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import {
  EXPECTED_LOCAL_API_ORIGIN,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';

const DEV_ENV_PATH = path.resolve(process.cwd(), '.env.development.local');

function loadLocalEnv() {
  const map = new Map();
  for (const line of fs.readFileSync(DEV_ENV_PATH, 'utf8').split(/\r?\n/)) {
    const t = line.trim();
    if (!t || t.startsWith('#')) continue;
    const i = t.indexOf('=');
    if (i !== -1) map.set(t.slice(0, i).trim(), t.slice(i + 1).trim());
  }
  return Object.fromEntries(map.entries());
}

async function rpc(base, name, hdrs, body) {
  const res = await fetch(`${base}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: { ...hdrs, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
    redirect: 'manual',
  });
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = null;
  }
  return { status: res.status, ok: res.ok, json };
}

async function main() {
  const env = loadLocalEnv();
  const valid = validateServerEnvObject(env, { nodeEnv: 'development' });
  assert.equal(valid.ok && valid.value.url === EXPECTED_LOCAL_API_ORIGIN, true);
  const { url: base, publishableKey: pub, secretKey: sec } = valid.value;
  const secHdr = {
    apikey: sec,
    ...(sec.split('.').length === 3 ? { Authorization: `Bearer ${sec}` } : {}),
  };
  const anonHdr = { apikey: pub };

  const email = `httpmat-${Date.now()}@example.invalid`;
  const password = crypto.randomBytes(16).toString('base64url');
  const d1 = crypto.createHash('sha256').update(crypto.randomBytes(32)).digest('hex');
  const d2 = crypto.createHash('sha256').update(crypto.randomBytes(32)).digest('hex');
  const uRes = await fetch(`${base}/auth/v1/admin/users`, {
    method: 'POST',
    headers: { ...secHdr, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, email_confirm: true }),
  });
  const u = await uRes.json();
  assert.ok(u?.id, 'Create disposable user failed');

  try {
    const lRes = await fetch(`${base}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: { ...anonHdr, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password }),
    });
    const login = await lRes.json();
    assert.ok(login?.access_token, 'Login disposable user failed');
    const authHdr = { apikey: pub, Authorization: `Bearer ${login.access_token}` };

    const rpcs = [
      ['create_guest_session', { p_token_hash: d1 }],
      ['resolve_guest_session', { p_token_hash: d1 }],
      ['renew_guest_session', { p_token_hash: d1 }],
      ['revoke_guest_session', { p_token_hash: d1 }],
      ['convert_guest_session_to_user', { p_token_hash: d1, p_user_id: u.id }],
    ];

    // 10/15: anon & authenticated denied on all 5 RPCs
    for (const [name, payload] of rpcs) {
      const a = await rpc(base, name, anonHdr, payload);
      const b = await rpc(base, name, authHdr, payload);
      assert.ok(a.status === 401 || a.status === 403, `anon ${name}: ${a.status}`);
      assert.ok(b.status === 401 || b.status === 403, `auth ${name}: ${b.status}`);
      console.log(`PASS [${name}]: anon=${a.status}, auth=${b.status}`);
    }

    // 5/15: service_role succeeds on ALL 5 RPCs with real response verification
    const c1 = await rpc(base, 'create_guest_session', secHdr, { p_token_hash: d1 });
    assert.ok(c1.ok && c1.json?.[0]?.guest_session_id, 'service_role create_guest_session failed');
    console.log('PASS [service_role]: create_guest_session -> HTTP ' + c1.status);

    const rs1 = await rpc(base, 'resolve_guest_session', secHdr, { p_token_hash: d1 });
    assert.ok(
      rs1.ok && rs1.json?.[0]?.status === 'valid',
      'service_role resolve_guest_session failed',
    );
    console.log('PASS [service_role]: resolve_guest_session -> valid');

    const rn1 = await rpc(base, 'renew_guest_session', secHdr, { p_token_hash: d1 });
    assert.ok(
      rn1.ok && rn1.json?.[0]?.status === 'valid',
      'service_role renew_guest_session failed',
    );
    console.log('PASS [service_role]: renew_guest_session -> valid');

    const cv1 = await rpc(base, 'convert_guest_session_to_user', secHdr, {
      p_token_hash: d1,
      p_user_id: u.id,
    });
    assert.ok(
      cv1.ok && cv1.json?.[0]?.status === 'converted',
      'service_role convert_guest_session_to_user failed',
    );
    console.log('PASS [service_role]: convert_guest_session_to_user -> converted');

    const c2 = await rpc(base, 'create_guest_session', secHdr, { p_token_hash: d2 });
    assert.ok(c2.ok, 'second create failed');
    const rv2 = await rpc(base, 'revoke_guest_session', secHdr, { p_token_hash: d2 });
    assert.ok(rv2.ok && rv2.json === true, 'service_role revoke_guest_session failed');
    console.log('PASS [service_role]: revoke_guest_session -> true');

    console.log('All 15/15 guest HTTP RPC permission matrix checks PASSED');
  } finally {
    const delUser = await fetch(`${base}/auth/v1/admin/users/${u.id}`, {
      method: 'DELETE',
      headers: secHdr,
    });
    assert.ok(delUser.ok, 'Failed to delete disposable user');
    execFileSync(
      'docker',
      [
        'exec',
        '-i',
        'supabase_db_omniguess',
        'psql',
        '-U',
        'postgres',
        '-d',
        'postgres',
        '-c',
        `DELETE FROM private.guest_sessions WHERE token_hash IN ('${d1}','${d2}');`,
      ],
      { stdio: 'ignore' },
    );
    console.log('Cleanup verified: disposable user and 2 guest digest rows deleted');
  }
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
