import fs from 'node:fs';
import path from 'node:path';

const TIMEOUT_MS = 10_000;

function loadEnvFile(filePath) {
  if (!fs.existsSync(filePath)) return;
  const content = fs.readFileSync(filePath, 'utf8');
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIndex = line.indexOf('=');
    if (eqIndex <= 0) continue;
    const key = line.slice(0, eqIndex).trim();
    if (Object.prototype.hasOwnProperty.call(process.env, key)) continue;
    let value = line.slice(eqIndex + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    process.env[key] = value;
  }
}

function isServiceRoleJwt(value) {
  const parts = value.split('.');
  if (parts.length !== 3) return false;
  try {
    const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
    return typeof payload === 'object' && payload !== null && payload.role === 'service_role';
  } catch {
    return false;
  }
}

function validateConfig() {
  const urlRaw = (process.env.NEXT_PUBLIC_SUPABASE_URL ?? '').trim();
  const keyRaw = (process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? '').trim();

  if (!urlRaw) {
    return { ok: false, message: 'NEXT_PUBLIC_SUPABASE_URL is missing.' };
  }
  let parsedUrl;
  try {
    parsedUrl = new URL(urlRaw);
  } catch {
    return { ok: false, message: 'NEXT_PUBLIC_SUPABASE_URL is not a valid URL.' };
  }
  if (parsedUrl.protocol !== 'https:' && parsedUrl.protocol !== 'http:') {
    return { ok: false, message: 'NEXT_PUBLIC_SUPABASE_URL must use http or https.' };
  }

  if (!keyRaw) {
    return { ok: false, message: 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY is missing.' };
  }
  if (keyRaw.startsWith('sb_secret_') || isServiceRoleJwt(keyRaw)) {
    return {
      ok: false,
      message:
        'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY must be a publishable/anon key, not a secret or service_role key.',
    };
  }

  return { ok: true, url: parsedUrl, key: keyRaw };
}

async function main() {
  // Load .env.local if variables are not already provided by the caller environment.
  loadEnvFile(path.resolve(process.cwd(), '.env.local'));

  const config = validateConfig();
  if (!config.ok) {
    console.error(`Environment configuration: Invalid (${config.message})`);
    process.exit(1);
  }
  console.log('Environment configuration: Valid');

  const endpoint = new URL('/rest/v1/', config.url);

  let response;
  try {
    // Use the apikey header only; do not send modern publishable keys as Bearer JWTs.
    response = await fetch(endpoint, {
      method: 'GET',
      headers: {
        apikey: config.key,
        Accept: 'application/openapi+json, application/json',
      },
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
  } catch (error) {
    if (error instanceof Error && error.name === 'TimeoutError') {
      console.error('Supabase Data API: Request timed out');
    } else {
      console.error('Supabase Data API: Network error (unable to reach configured endpoint)');
    }
    process.exit(1);
  }

  console.log('Supabase Data API: Reachable');

  if (response.status === 401 || response.status === 403) {
    // Modern Supabase projects restrict OpenAPI root discovery on /rest/v1/ for
    // publishable keys. Confirm API key acceptance against the public Auth settings
    // endpoint using only the apikey header (never Bearer JWT).
    let authCheck;
    try {
      authCheck = await fetch(new URL('/auth/v1/settings', config.url), {
        method: 'GET',
        headers: {
          apikey: config.key,
          Accept: 'application/json',
        },
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    } catch (error) {
      if (error instanceof Error && error.name === 'TimeoutError') {
        console.error('Supabase Auth API: Request timed out');
      } else {
        console.error('Supabase Auth API: Network error (unable to verify API key)');
      }
      process.exit(1);
    }

    if (authCheck.status === 401 || authCheck.status === 403) {
      console.error(`API key authentication: Rejected (HTTP ${authCheck.status})`);
      process.exit(1);
    }
    if (!authCheck.ok) {
      console.error(`Supabase Auth API: Unexpected response status (HTTP ${authCheck.status})`);
      process.exit(1);
    }
    const authContentType = (authCheck.headers.get('content-type') ?? '').toLowerCase();
    if (!authContentType.includes('json')) {
      console.error('Supabase Auth API: Unexpected response content type');
      process.exit(1);
    }

    console.log(
      'API key authentication: Accepted (via /auth/v1/settings; /rest/v1/ root restricted)',
    );
    console.log('Connection verification: Passed');
    return;
  }

  if (!response.ok) {
    console.error(`Supabase Data API: Unexpected response status (HTTP ${response.status})`);
    process.exit(1);
  }

  const contentType = (response.headers.get('content-type') ?? '').toLowerCase();
  if (!contentType.includes('json')) {
    console.error('Supabase Data API: Unexpected response content type');
    process.exit(1);
  }

  console.log('API key authentication: Accepted');
  console.log('Connection verification: Passed');
}

main().catch(() => {
  console.error('Connection verification: Unexpected error');
  process.exit(1);
});
