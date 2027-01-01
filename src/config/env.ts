import { z } from 'zod';

const DEFAULT_APP_URL = 'http://localhost:3000';

const publicUrlSchema = z
  .string()
  .trim()
  .min(1, 'NEXT_PUBLIC_SUPABASE_URL is required.')
  .refine(
    (value) => {
      try {
        const parsed = new URL(value);
        return parsed.protocol === 'https:' || parsed.protocol === 'http:';
      } catch {
        return false;
      }
    },
    { message: 'NEXT_PUBLIC_SUPABASE_URL must be a valid http(s) URL.' },
  );

const publishableKeySchema = z
  .string()
  .trim()
  .min(1, 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY is required.')
  .refine((value) => !value.startsWith('sb_secret_'), {
    message:
      'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY must be a publishable key, not a secret (sb_secret_*) key.',
  })
  .refine(
    (value) => {
      // Guard against accidentally pasting a legacy service_role JWT into the public env var.
      const parts = value.split('.');
      if (parts.length !== 3) return true;
      try {
        const payloadJson =
          typeof atob === 'function'
            ? atob(parts[1].replace(/-/g, '+').replace(/_/g, '/'))
            : Buffer.from(parts[1], 'base64url').toString('utf8');
        const payload: unknown = JSON.parse(payloadJson);
        return (
          typeof payload !== 'object' ||
          payload === null ||
          (payload as Record<string, unknown>).role !== 'service_role'
        );
      } catch {
        return true;
      }
    },
    {
      message:
        'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY must be a publishable/anon key, not a service_role key.',
    },
  );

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
 * Uses explicit process.env.NEXT_PUBLIC_* references for Next.js client bundling.
 * Never echoes raw environment variable values in errors.
 */
export function getSupabasePublicConfig(): SupabasePublicConfig {
  const urlResult = publicUrlSchema.safeParse(process.env.NEXT_PUBLIC_SUPABASE_URL ?? '');
  if (!urlResult.success) {
    throw new Error(
      urlResult.error.issues[0]?.message ?? 'Invalid NEXT_PUBLIC_SUPABASE_URL configuration.',
    );
  }

  const keyResult = publishableKeySchema.safeParse(
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? '',
  );
  if (!keyResult.success) {
    throw new Error(
      keyResult.error.issues[0]?.message ??
        'Invalid NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY configuration.',
    );
  }

  return {
    url: urlResult.data,
    publishableKey: keyResult.data,
  };
}
