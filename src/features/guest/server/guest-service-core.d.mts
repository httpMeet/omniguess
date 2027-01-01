import type { GuestConversionResult, GuestIdentityResolution } from '@/features/guest/types/guest';

export type GuestServiceDeps = {
  getCookie: (name: string) => Promise<string | undefined>;
  setCookie: (
    name: string,
    value: string,
    options: {
      httpOnly: true;
      sameSite: 'lax';
      path: '/';
      secure: boolean;
      expires: Date;
    },
  ) => Promise<void>;
  rpc: (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: unknown }>;
  getCurrentSecret: () => string | undefined;
  getPreviousSecret: () => string | undefined;
  isSecure: () => boolean;
};

export function createGuestService(deps: GuestServiceDeps): {
  resolveGuestIdentity: () => Promise<GuestIdentityResolution>;
  clearGuestIdentity: () => Promise<void>;
  ensureGuestIdentityForGameStart: () => Promise<GuestIdentityResolution>;
  renewGuestActivity: () => Promise<GuestIdentityResolution>;
  convertGuestIdentity: (userId: string) => Promise<GuestConversionResult>;
};
