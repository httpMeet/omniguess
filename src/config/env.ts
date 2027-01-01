import { z } from 'zod';
import {
  isLoopbackUrl,
  validatePublishableKey,
  validateSupabaseUrl,
} from '@/config/supabase-env-core.mjs';

export { isLoopbackUrl };

const DEFAULT_APP_URL = 'http://localhost:3000';

const appUrlSchema = z
  .string()
  .trim()
  .refine(
    (value) => {
      try {
        const parsed = new URL(value);
        return parsed.protocol === 'https:' || parsed.protocol === 'http:';
      } catch {
        return false;
      }
    },
    { message: 'NEXT_PUBLIC_APP_URL must be a valid http(s) URL.' },
  );

export type SupabasePublicConfig = {
  readonly url: string;
  readonly publishableKey: string;
};

/**
 * Returns the validated public application base URL, defaulting to http://localhost:3000.
 * Never logs or includes raw environment values in error messages.
 */
export function getAppUrl(): string {
  const raw = process.env.NEXT_PUBLIC_APP_URL;
  if (!raw || raw.trim() === '') return DEFAULT_APP_URL;
  const result = appUrlSchema.safeParse(raw);
  if (!result.success) {
    throw new Error(
      result.error.issues[0]?.message ?? 'Invalid NEXT_PUBLIC_APP_URL configuration.',
    );
  }
  return result.data;
}

/**
 * Lazily validates and returns public Supabase connection configuration.
 * Reuses shared validation from `supabase-env-core.mjs`.
 * Uses explicit process.env.NEXT_PUBLIC_* references for Next.js client bundling.
 * Never echoes raw environment variable values in errors.
 */
export function getSupabasePublicConfig(): SupabasePublicConfig {
  const urlResult = validateSupabaseUrl(process.env.NEXT_PUBLIC_SUPABASE_URL, {
    nodeEnv: process.env.NODE_ENV,
  });
  if (!urlResult.ok) {
    throw new Error(urlResult.error);
  }

  const keyResult = validatePublishableKey(process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY);
  if (!keyResult.ok) {
    throw new Error(keyResult.error);
  }

  return {
    url: urlResult.value,
    publishableKey: keyResult.value,
  };
}
