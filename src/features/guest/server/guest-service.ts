import 'server-only';

import { cookies } from 'next/headers';
import { createAdminClient } from '@/lib/supabase/admin';
import { createGuestService } from '@/features/guest/server/guest-service-core.mjs';
import type { GuestConversionResult, GuestIdentityResolution } from '@/features/guest/types/guest';

function getDefaultService() {
  return createGuestService({
    getCookie: async (name) => (await cookies()).get(name)?.value,
    setCookie: async (name, value, options) => {
      (await cookies()).set(name, value, options);
    },
    rpc: async (name, args) => {
      const admin = createAdminClient();
      return admin.rpc(name, args);
    },
    getCurrentSecret: () => process.env.GUEST_COOKIE_SECRET,
    getPreviousSecret: () => process.env.GUEST_COOKIE_PREVIOUS_SECRET,
    isSecure: () => process.env.SUPABASE_TARGET === 'hosted',
  });
}

export async function resolveGuestIdentity(): Promise<GuestIdentityResolution> {
  return getDefaultService().resolveGuestIdentity();
}

export async function clearGuestIdentity(): Promise<void> {
  return getDefaultService().clearGuestIdentity();
}

export async function ensureGuestIdentityForGameStart(): Promise<GuestIdentityResolution> {
  return getDefaultService().ensureGuestIdentityForGameStart();
}

export async function renewGuestActivity(): Promise<GuestIdentityResolution> {
  return getDefaultService().renewGuestActivity();
}

export async function convertGuestIdentity(userId: string): Promise<GuestConversionResult> {
  return getDefaultService().convertGuestIdentity(userId);
}
