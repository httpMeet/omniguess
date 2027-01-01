import { z } from 'zod';
import {
  buildGuestCookieAttributes,
  generateGuestToken,
  hashGuestToken,
  signGuestCookieValue,
  validateGuestSecrets,
  verifyGuestCookieValue,
} from './guest-token-core.mjs';

const uuidSchema = z.string().uuid();
const isoDateSchema = z.string().refine((v) => !Number.isNaN(Date.parse(v)), {
  message: 'Invalid ISO timestamp',
});

const createResponseSchema = z
  .array(
    z.object({
      guest_session_id: uuidSchema,
      expires_at: isoDateSchema,
    }),
  )
  .length(1);

const resolveRenewResponseSchema = z
  .array(
    z.object({
      status: z.enum(['missing', 'invalid', 'expired', 'converted', 'revoked', 'valid']),
      guest_session_id: uuidSchema.nullable(),
      expires_at: isoDateSchema.nullable(),
    }),
  )
  .length(1);

const convertResponseSchema = z
  .array(
    z.object({
      status: z.enum([
        'converted',
        'already_converted',
        'missing',
        'invalid',
        'expired',
        'revoked',
      ]),
      transferred_sessions: z.number().int().min(0),
      skipped_conflicts: z.number().int().min(0),
    }),
  )
  .length(1);

export function createGuestService(deps) {
  function readSecrets() {
    const res = validateGuestSecrets(deps.getCurrentSecret(), deps.getPreviousSecret());
    if (!res.ok) throw new Error(res.error);
    return res.value;
  }

  function cookieName() {
    return buildGuestCookieAttributes(new Date(0), deps.isSecure()).name;
  }

  async function resolveGuestIdentity() {
    const rawCookie = await deps.getCookie(cookieName());
    if (!rawCookie) return { status: 'missing' };

    const { current, previous } = readSecrets();
    const verified = verifyGuestCookieValue(rawCookie, current, previous);
    if (!verified.ok) return { status: 'invalid' };

    try {
      const { data, error } = await deps.rpc('resolve_guest_session', {
        p_token_hash: verified.tokenHash,
      });
      if (error) return { status: 'error' };

      const parsed = resolveRenewResponseSchema.safeParse(data);
      if (!parsed.success) return { status: 'error' };

      const row = parsed.data[0];
      if (row.status === 'valid' && row.guest_session_id && row.expires_at) {
        return {
          status: 'valid',
          guestSessionId: row.guest_session_id,
          expiresAt: row.expires_at,
          needsResign: verified.usedPreviousKey,
        };
      }
      if (row.status === 'missing' || row.status === 'invalid') {
        return { status: row.status };
      }
      if (
        (row.status === 'expired' || row.status === 'converted' || row.status === 'revoked') &&
        row.guest_session_id &&
        row.expires_at
      ) {
        return {
          status: row.status,
          guestSessionId: row.guest_session_id,
          expiresAt: row.expires_at,
        };
      }
      return { status: 'error' };
    } catch {
      return { status: 'error' };
    }
  }

  async function clearGuestIdentity() {
    const attrs = buildGuestCookieAttributes(new Date(0), deps.isSecure());
    await deps.setCookie(attrs.name, '', {
      httpOnly: attrs.httpOnly,
      sameSite: attrs.sameSite,
      path: attrs.path,
      secure: attrs.secure,
      expires: attrs.expires,
    });
  }

  async function ensureGuestIdentityForGameStart() {
    const existing = await resolveGuestIdentity();
    if (existing.status === 'error') {
      return { status: 'error' };
    }

    const secure = deps.isSecure();
    const { current, previous } = readSecrets();

    if (existing.status === 'valid') {
      if (existing.needsResign) {
        const attrs = buildGuestCookieAttributes(new Date(existing.expiresAt), secure);
        const raw = await deps.getCookie(attrs.name);
        const verified = raw ? verifyGuestCookieValue(raw, current, previous) : null;
        if (verified && verified.ok) {
          await deps.setCookie(attrs.name, signGuestCookieValue(verified.token, current), {
            httpOnly: attrs.httpOnly,
            sameSite: attrs.sameSite,
            path: attrs.path,
            secure: attrs.secure,
            expires: attrs.expires,
          });
        }
      }
      return existing;
    }

    try {
      const token = generateGuestToken();
      const tokenHash = hashGuestToken(token);
      const { data, error } = await deps.rpc('create_guest_session', {
        p_token_hash: tokenHash,
      });
      if (error) return { status: 'error' };

      const parsed = createResponseSchema.safeParse(data);
      if (!parsed.success) return { status: 'error' };

      const created = parsed.data[0];
      const attrs = buildGuestCookieAttributes(new Date(created.expires_at), secure);
      await deps.setCookie(attrs.name, signGuestCookieValue(token, current), {
        httpOnly: attrs.httpOnly,
        sameSite: attrs.sameSite,
        path: attrs.path,
        secure: attrs.secure,
        expires: attrs.expires,
      });

      return {
        status: 'valid',
        guestSessionId: created.guest_session_id,
        expiresAt: created.expires_at,
        needsResign: false,
      };
    } catch {
      return { status: 'error' };
    }
  }

  async function renewGuestActivity() {
    const secure = deps.isSecure();
    const raw = await deps.getCookie(cookieName());
    if (!raw) return { status: 'missing' };

    const { current, previous } = readSecrets();
    const verified = verifyGuestCookieValue(raw, current, previous);
    if (!verified.ok) return { status: 'invalid' };

    try {
      const { data, error } = await deps.rpc('renew_guest_session', {
        p_token_hash: verified.tokenHash,
      });
      if (error) return { status: 'error' };

      const parsed = resolveRenewResponseSchema.safeParse(data);
      if (!parsed.success) return { status: 'error' };

      const row = parsed.data[0];
      if (row.status === 'valid' && row.guest_session_id && row.expires_at) {
        const attrs = buildGuestCookieAttributes(new Date(row.expires_at), secure);
        await deps.setCookie(attrs.name, signGuestCookieValue(verified.token, current), {
          httpOnly: attrs.httpOnly,
          sameSite: attrs.sameSite,
          path: attrs.path,
          secure: attrs.secure,
          expires: attrs.expires,
        });
        return {
          status: 'valid',
          guestSessionId: row.guest_session_id,
          expiresAt: row.expires_at,
          needsResign: false,
        };
      }
      if (
        (row.status === 'expired' || row.status === 'converted' || row.status === 'revoked') &&
        row.guest_session_id &&
        row.expires_at
      ) {
        return {
          status: row.status,
          guestSessionId: row.guest_session_id,
          expiresAt: row.expires_at,
        };
      }
      return { status: row.status === 'missing' ? 'missing' : 'invalid' };
    } catch {
      return { status: 'error' };
    }
  }

  async function convertGuestIdentity(userId) {
    const raw = await deps.getCookie(cookieName());
    if (!raw) return { status: 'missing', transferredSessions: 0, skippedConflicts: 0 };

    const { current, previous } = readSecrets();
    const verified = verifyGuestCookieValue(raw, current, previous);
    if (!verified.ok) return { status: 'invalid', transferredSessions: 0, skippedConflicts: 0 };

    const { data, error } = await deps.rpc('convert_guest_session_to_user', {
      p_token_hash: verified.tokenHash,
      p_user_id: userId,
    });
    if (error) {
      throw new Error('Guest session conversion failed.');
    }
    const parsed = convertResponseSchema.safeParse(data);
    if (!parsed.success) {
      throw new Error('Malformed guest conversion response.');
    }

    const row = parsed.data[0];
    if (row.status === 'converted' || row.status === 'already_converted') {
      await clearGuestIdentity();
    }
    return {
      status: row.status,
      transferredSessions: row.transferred_sessions,
      skippedConflicts: row.skipped_conflicts,
    };
  }

  return {
    resolveGuestIdentity,
    clearGuestIdentity,
    ensureGuestIdentityForGameStart,
    renewGuestActivity,
    convertGuestIdentity,
  };
}
