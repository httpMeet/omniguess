export type GuestIdentityStatus =
  'missing' | 'invalid' | 'expired' | 'converted' | 'revoked' | 'valid' | 'error';

export type GuestIdentityResolution =
  | {
      readonly status: 'valid';
      readonly guestSessionId: string;
      readonly expiresAt: string;
      readonly needsResign: boolean;
    }
  | { readonly status: 'missing' | 'invalid' | 'error' }
  | {
      readonly status: 'expired' | 'converted' | 'revoked';
      readonly guestSessionId: string;
      readonly expiresAt: string;
    };

export type GuestConversionResult = {
  readonly status:
    'converted' | 'already_converted' | 'missing' | 'invalid' | 'expired' | 'revoked';
  readonly transferredSessions: number;
  readonly skippedConflicts: number;
};
