import 'server-only';

import { validateServerEnvObject, type SupabaseTarget } from '@/config/supabase-env-core.mjs';
import type { SupabasePublicConfig } from '@/config/env';

export type { SupabaseTarget };

export type SupabaseServerConfig = SupabasePublicConfig & {
  readonly target: SupabaseTarget;
  readonly secretKey: string;
};

/**
 * Lazily validates server-only Supabase configuration via shared `supabase-env-core.mjs`.
 * Prevents local/hosted credential mixing and never echoes raw values in error messages.
 */
export function getSupabaseServerConfig(): SupabaseServerConfig {
  const result = validateServerEnvObject(
    {
      SUPABASE_TARGET: process.env.SUPABASE_TARGET,
      NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
      SUPABASE_SECRET_KEY: process.env.SUPABASE_SECRET_KEY,
      NODE_ENV: process.env.NODE_ENV,
    },
    { nodeEnv: process.env.NODE_ENV },
  );

  if (!result.ok) {
    throw new Error(result.error);
  }

  return result.value;
}
