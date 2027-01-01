import 'server-only';

import { cookies } from 'next/headers';
import { createServerClient } from '@supabase/ssr';
import type { SupabaseClient } from '@supabase/supabase-js';
import { getSupabasePublicConfig } from '@/config/env';

function isReadOnlyCookieStoreError(error: unknown): boolean {
  if (!(error instanceof Error)) return false;
  return error.message.includes('Cookies can only be modified in a Server Action or Route Handler');
}

/**
 * Creates a request-scoped Supabase client for Server Components, Route Handlers,
 * and Server Actions. Never share or cache this instance across requests.
 *
 * When generated PostgreSQL types are added in a future phase (e.g. from
 * `src/types/database.ts`), pass `Database` as the type parameter here and
 * in `src/lib/supabase/client.ts`.
 */
export async function createClient(): Promise<SupabaseClient> {
  const { url, publishableKey } = getSupabasePublicConfig();
  const cookieStore = await cookies();

  return createServerClient(url, publishableKey, {
    cookies: {
      getAll() {
        return cookieStore.getAll();
      },
      setAll(cookiesToSet) {
        try {
          for (const { name, value, options } of cookiesToSet) {
            cookieStore.set(name, value, options);
          }
        } catch (error) {
          // Server Components cannot mutate response cookies directly; Route Handlers
          // and Server Actions can. Re-throw any unexpected error instead of hiding it.
          if (isReadOnlyCookieStoreError(error)) {
            return;
          }
          throw error;
        }
      },
    },
  });
}
