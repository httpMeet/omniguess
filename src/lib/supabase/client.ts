import { createBrowserClient } from '@supabase/ssr';
import type { SupabaseClient } from '@supabase/supabase-js';
import { getSupabasePublicConfig } from '@/config/env';

/**
 * Creates (or reuses the singleton) Supabase client for browser components.
 *
 * When generated PostgreSQL types are added in a future phase (e.g. from
 * `src/types/database.ts`), pass `Database` as the type parameter here and
 * in `src/lib/supabase/server.ts`.
 */
export function createClient(): SupabaseClient {
  if (typeof window === 'undefined') {
    throw new Error(
      'The Supabase browser client cannot be initialized on the server. Use @/lib/supabase/server instead.',
    );
  }

  const { url, publishableKey } = getSupabasePublicConfig();

  return createBrowserClient(url, publishableKey, {
    isSingleton: true,
  });
}
