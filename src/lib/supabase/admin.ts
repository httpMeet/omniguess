import 'server-only';

import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { getSupabaseServerConfig } from '@/config/server-env';

/**
 * Creates a privileged, server-only Supabase client for explicitly authorized
 * backend operations (Route Handlers / Server Actions / future trusted RPC calls).
 *
 * Security boundaries:
 * - Never import or expose this module from client components or barrel files.
 * - Never inherits request cookies or browser auth state.
 * - Possessing a secret key does NOT expose the unexposed `private` schema via PostgREST;
 *   future gameplay operations must invoke narrowly scoped authorized RPCs.
 */
export function createAdminClient(): SupabaseClient {
  const { url, secretKey } = getSupabaseServerConfig();

  return createClient(url, secretKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}
