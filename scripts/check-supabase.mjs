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
    console.error(
      'Environment configuration: Missing .env.development.local (run `npm run env:local`)',
    );
    process.exit(1);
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

async function fetchNoRedirect(url, headers) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    return await fetch(url, {
      method: 'GET',
      headers,
      redirect: 'manual',
      signal: controller.signal,
    });
  } finally {
    clearTimeout(timer);
  }
}

async function main() {
  const envObj = loadLocalEnv();
  const result = validateServerEnvObject(envObj, { nodeEnv: 'development' });
  if (
    !result.ok ||
    result.value.target !== 'local' ||
    result.value.url !== EXPECTED_LOCAL_API_ORIGIN
  ) {
    console.error(
      `Environment configuration: Invalid (${result.ok ? 'must use exact local target' : result.error})`,
    );
    process.exit(1);
  }

  const { url, publishableKey, secretKey } = result.value;
  console.log('Environment configuration: Valid (exact local origin verified)');

  try {
    const authRes = await fetchNoRedirect(`${url}/auth/v1/settings`, { apikey: publishableKey });
    if (authRes.status >= 300 && authRes.status < 400) {
      console.error(
        `Publishable key verification: Rejected unexpected redirect (HTTP ${authRes.status})`,
      );
      process.exit(1);
    }
    if (!authRes.ok) {
      console.error(`Publishable key verification: Failed (HTTP ${authRes.status})`);
      process.exit(1);
    }
    console.log('Publishable key authentication: Accepted');

    // Verify privileged server authorization against Admin Auth endpoint (rejects anon keys).
    const headers = { apikey: secretKey };
    if (secretKey.split('.').length === 3) {
      headers.Authorization = `Bearer ${secretKey}`;
    }
    const adminRes = await fetchNoRedirect(`${url}/auth/v1/admin/users?page=1&per_page=1`, headers);
    if (adminRes.status >= 300 && adminRes.status < 400) {
      console.error(
        `Server key verification: Rejected unexpected redirect (HTTP ${adminRes.status})`,
      );
      process.exit(1);
    }
    if (!adminRes.ok) {
      console.error(`Server key verification: Failed (HTTP ${adminRes.status})`);
      process.exit(1);
    }
    console.log('Server key privileged authorization: Accepted');
    console.log('Supabase local connectivity: Passed');
  } catch (err) {
    const reason = err?.name === 'AbortError' ? 'Timeout' : 'Network error';
    console.error(`Supabase local connectivity: Failed (${reason})`);
    process.exit(1);
  }
}

main();
