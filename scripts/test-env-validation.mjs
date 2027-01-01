import assert from 'node:assert/strict';
import {
  EXPECTED_LOCAL_API_ORIGIN,
  detectConflictingOverrides,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';

// Exercises the ACTUAL shared validation functions (zero duplicated rules).
// Synthetic credentials only — zero real credentials, zero network calls.
const fakeJwt = (role) =>
  `eyJhbGciOiJIUzI1NiJ9.${Buffer.from(JSON.stringify({ role })).toString('base64url')}.sig`;

const validLocal = {
  NODE_ENV: 'development',
  SUPABASE_TARGET: 'local',
  NEXT_PUBLIC_SUPABASE_URL: EXPECTED_LOCAL_API_ORIGIN,
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_mock_key_12345',
  SUPABASE_SECRET_KEY: 'sb_secret_mock_key_12345',
};

const validHosted = {
  NODE_ENV: 'production',
  SUPABASE_TARGET: 'hosted',
  NEXT_PUBLIC_SUPABASE_URL: 'https://example-project.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_hosted_mock_123',
  SUPABASE_SECRET_KEY: 'sb_secret_hosted_mock_123',
};

const negativeCases = [
  [
    'review reproduction (127.0.0.1:3000 + fake keys)',
    {
      SUPABASE_TARGET: 'local',
      NEXT_PUBLIC_SUPABASE_URL: 'http://127.0.0.1:3000',
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'fake',
      SUPABASE_SECRET_KEY: 'fake',
    },
  ],
  ['missing URL', { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: '' }],
  ['missing target', { ...validLocal, SUPABASE_TARGET: '' }],
  ['missing publishable key', { ...validLocal, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: '' }],
  ['missing server secret', { ...validLocal, SUPABASE_SECRET_KEY: '' }],
  [
    'unknown publishable key format',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'fake' },
  ],
  ['unknown secret key format', { ...validLocal, SUPABASE_SECRET_KEY: 'fake' }],
  [
    'malformed legacy JWT',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'aaa.!!!not-json!!!.ccc' },
  ],
  [
    'public key in secret variable',
    { ...validLocal, SUPABASE_SECRET_KEY: 'sb_publishable_wrong_12345' },
  ],
  [
    'secret key in public variable',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_wrong_12345' },
  ],
  ['legacy anon JWT in secret variable', { ...validLocal, SUPABASE_SECRET_KEY: fakeJwt('anon') }],
  [
    'legacy service_role JWT in public variable',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: fakeJwt('service_role') },
  ],
  ['incorrect local port', { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'http://127.0.0.1:54399' }],
  [
    'unexpected local hostname',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'http://localhost:54321' },
  ],
  [
    'unexpected URL path',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'http://127.0.0.1:54321/rest/v1' },
  ],
  [
    'unexpected query string',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'http://127.0.0.1:54321?x=1' },
  ],
  [
    'embedded URL credentials',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'http://user:pass@127.0.0.1:54321' },
  ],
  [
    'hosted URL during local target',
    { ...validLocal, NEXT_PUBLIC_SUPABASE_URL: 'https://demo.supabase.co' },
  ],
  [
    'loopback URL during hosted target',
    { ...validHosted, NEXT_PUBLIC_SUPABASE_URL: EXPECTED_LOCAL_API_ORIGIN },
  ],
  [
    'hosted HTTP URL rejected',
    { ...validHosted, NEXT_PUBLIC_SUPABASE_URL: 'http://example-project.supabase.co' },
  ],
];

for (const [name, env] of negativeCases) {
  const res = validateServerEnvObject(env);
  assert.equal(res.ok, false, `Expected failure for: ${name}`);
  console.log(`PASS [reject]: ${name}`);
}

assert.equal(validateServerEnvObject(validLocal).ok, true);
console.log('PASS [accept]: valid local configuration');

assert.equal(validateServerEnvObject(validHosted).ok, true);
console.log('PASS [accept]: valid synthetic hosted configuration');

// Valid local production-preview configuration (NODE_ENV=production + SUPABASE_TARGET=local)
assert.equal(
  validateServerEnvObject({ ...validLocal, NODE_ENV: 'production' }, { nodeEnv: 'production' }).ok,
  true,
);
console.log('PASS [accept]: valid local production-preview configuration');

// Conflicting process override detection
const fileMap = new Map(Object.entries(validLocal));
const conflicts = detectConflictingOverrides(fileMap, {
  NEXT_PUBLIC_SUPABASE_URL: 'https://hosted.supabase.co',
});
assert.deepEqual(conflicts, ['NEXT_PUBLIC_SUPABASE_URL']);
console.log('PASS [detect]: conflicting process env override detected');

console.log(`All ${negativeCases.length + 4} shared env validation tests PASSED`);
