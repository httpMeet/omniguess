export const EXPECTED_LOCAL_API_ORIGIN = 'http://127.0.0.1:54321';
export const LOOPBACK_HOSTNAMES = new Set(['127.0.0.1', 'localhost', '[::1]', '::1']);
export const MANAGED_ENV_KEYS = [
  'NEXT_PUBLIC_APP_URL',
  'SUPABASE_TARGET',
  'NEXT_PUBLIC_SUPABASE_URL',
  'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY',
  'SUPABASE_SECRET_KEY',
  'GUEST_COOKIE_SECRET',
];

export const OPTIONAL_MANAGED_ENV_KEYS = ['GUEST_COOKIE_PREVIOUS_SECRET'];

export function isLoopbackUrl(value) {
  try {
    return LOOPBACK_HOSTNAMES.has(new URL(value).hostname);
  } catch {
    return false;
  }
}

export function decodeJwtRole(value) {
  const parts = value.split('.');
  if (parts.length !== 3) return { isJwt: false, valid: false, role: null };
  if (parts.some((p) => p.length === 0)) return { isJwt: true, valid: false, role: null };
  try {
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const json =
      typeof atob === 'function'
        ? atob(base64.padEnd(Math.ceil(base64.length / 4) * 4, '='))
        : Buffer.from(parts[1], 'base64url').toString('utf8');
    const payload = JSON.parse(json);
    if (typeof payload !== 'object' || payload === null || Array.isArray(payload)) {
      return { isJwt: true, valid: false, role: null };
    }
    const role = typeof payload.role === 'string' ? payload.role : null;
    return { isJwt: true, valid: true, role };
  } catch {
    return { isJwt: true, valid: false, role: null };
  }
}

export function validateSupabaseUrl(rawUrl, options = {}) {
  const { target, nodeEnv } = options;
  const value = typeof rawUrl === 'string' ? rawUrl.trim() : '';
  if (!value) {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_URL is required.' };
  }

  let parsed;
  try {
    parsed = new URL(value);
  } catch {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_URL must be a valid URL.' };
  }

  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_URL must use http or https protocol.' };
  }

  if (parsed.username || parsed.password) {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_URL must not contain embedded credentials.' };
  }

  if (parsed.search || parsed.hash) {
    return {
      ok: false,
      error: 'NEXT_PUBLIC_SUPABASE_URL must not contain query strings or fragments.',
    };
  }

  if (parsed.pathname !== '/' && parsed.pathname !== '') {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_URL must not contain an unexpected path.' };
  }

  if (nodeEnv === 'development' && !isLoopbackUrl(parsed.origin)) {
    return {
      ok: false,
      error:
        'NEXT_PUBLIC_SUPABASE_URL must point to the local Supabase loopback origin in development.',
    };
  }

  if (target === 'local' && parsed.origin !== EXPECTED_LOCAL_API_ORIGIN) {
    return {
      ok: false,
      error: `SUPABASE_TARGET is "local" so NEXT_PUBLIC_SUPABASE_URL must equal ${EXPECTED_LOCAL_API_ORIGIN}.`,
    };
  }

  if (target === 'hosted') {
    if (isLoopbackUrl(parsed.origin)) {
      return {
        ok: false,
        error: 'SUPABASE_TARGET is "hosted" so NEXT_PUBLIC_SUPABASE_URL cannot be a loopback host.',
      };
    }
    if (parsed.protocol !== 'https:') {
      return {
        ok: false,
        error: 'SUPABASE_TARGET is "hosted" so NEXT_PUBLIC_SUPABASE_URL must use https.',
      };
    }
  }

  return { ok: true, value: parsed.origin };
}

export function validatePublishableKey(rawKey) {
  const value = typeof rawKey === 'string' ? rawKey.trim() : '';
  if (!value) {
    return { ok: false, error: 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY is required.' };
  }
  if (value.startsWith('sb_secret_')) {
    return {
      ok: false,
      error:
        'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY must be a publishable key, not a secret (sb_secret_*) key.',
    };
  }
  if (/^sb_publishable_[A-Za-z0-9_-]{8,}$/.test(value)) {
    return { ok: true, value };
  }
  const jwt = decodeJwtRole(value);
  if (jwt.isJwt) {
    if (!jwt.valid) {
      return {
        ok: false,
        error: 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY contains a malformed legacy JWT payload.',
      };
    }
    if (jwt.role !== 'anon') {
      return {
        ok: false,
        error:
          'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY legacy JWT must carry role "anon", not another role.',
      };
    }
    return { ok: true, value };
  }
  return {
    ok: false,
    error:
      'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY must be a valid sb_publishable_* key or legacy anon JWT.',
  };
}

export function validateSecretKey(rawKey) {
  const value = typeof rawKey === 'string' ? rawKey.trim() : '';
  if (!value) {
    return { ok: false, error: 'SUPABASE_SECRET_KEY is required.' };
  }
  if (value.startsWith('sb_publishable_')) {
    return {
      ok: false,
      error:
        'SUPABASE_SECRET_KEY must be a server secret key, not a publishable (sb_publishable_*) key.',
    };
  }
  if (/^sb_secret_[A-Za-z0-9_-]{8,}$/.test(value)) {
    return { ok: true, value };
  }
  const jwt = decodeJwtRole(value);
  if (jwt.isJwt) {
    if (!jwt.valid) {
      return {
        ok: false,
        error: 'SUPABASE_SECRET_KEY contains a malformed legacy JWT payload.',
      };
    }
    if (jwt.role !== 'service_role') {
      return {
        ok: false,
        error: 'SUPABASE_SECRET_KEY legacy JWT must carry role "service_role", not another role.',
      };
    }
    return { ok: true, value };
  }
  return {
    ok: false,
    error: 'SUPABASE_SECRET_KEY must be a valid sb_secret_* key or legacy service_role JWT.',
  };
}

export function validateServerEnvObject(env, options = {}) {
  const target = typeof env.SUPABASE_TARGET === 'string' ? env.SUPABASE_TARGET.trim() : '';
  if (target !== 'local' && target !== 'hosted') {
    return {
      ok: false,
      error: 'SUPABASE_TARGET must be explicitly set to "local" or "hosted".',
    };
  }

  const urlRes = validateSupabaseUrl(env.NEXT_PUBLIC_SUPABASE_URL, {
    target,
    nodeEnv: options.nodeEnv ?? env.NODE_ENV,
  });
  if (!urlRes.ok) return urlRes;

  const pubRes = validatePublishableKey(env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY);
  if (!pubRes.ok) return pubRes;

  const secRes = validateSecretKey(env.SUPABASE_SECRET_KEY);
  if (!secRes.ok) return secRes;

  if (pubRes.value === secRes.value) {
    return {
      ok: false,
      error: 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY and SUPABASE_SECRET_KEY must be distinct.',
    };
  }

  return {
    ok: true,
    value: {
      target,
      url: urlRes.value,
      publishableKey: pubRes.value,
      secretKey: secRes.value,
    },
  };
}

export function detectConflictingOverrides(fileEnv, processEnv) {
  const conflicts = [];
  for (const key of [...MANAGED_ENV_KEYS, ...OPTIONAL_MANAGED_ENV_KEYS]) {
    const procVal = processEnv[key];
    const fileVal = fileEnv.get(key) ?? '';
    if (typeof procVal === 'string' && procVal.trim() !== '' && procVal.trim() !== fileVal) {
      conflicts.push(key);
    }
  }
  return conflicts;
}
