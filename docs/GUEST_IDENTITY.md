# Guest Identity Architecture (Phase 4D.2B)

Server-backed, cookie-authenticated anonymous guest identity for OmniGuess.

## Lifecycle Rules

- **Lazy creation**: Homepage, collection selection, and mode selection **never** create a guest identity. Creation happens only on the first genuine gameplay start request (`ensureGuestIdentityForGameStart()`).
- **30-day sliding expiration**: Renewed atomically only on meaningful gameplay actions (`renewGuestActivity()`). Passive visits, navigation, refreshes, and theme/settings changes never renew expiration.
- **No fingerprinting / no recovery codes**: Clearing cookies makes the previous identity inaccessible.
- **Credential retirement**: Deleting a converted destination `auth.users` account permanently sets `private.guest_sessions.revoked_at`, preventing reactivation of the old guest cookie.

## Cookie & Signing Secret Format

- **Versioned format**: `v1.<32-byte-base64url-token>.<32-byte-hmac-sha256-base64url>`
- **Cookie name**: `omniguess_guest` (local HTTP), `__Host-omniguess_guest` (HTTPS production)
- **Attributes**: `HttpOnly`, `SameSite=Lax`, `Path=/`, `Secure` (HTTPS only), no broad `Domain`.
- **Database storage**: SHA-256 hex digest ONLY (`private.guest_sessions.token_hash`). Raw tokens never reach PostgreSQL or browser JS storage.
- **Secrets**: `GUEST_COOKIE_SECRET` (32+ random bytes Base64URL, generated once by `npm run env:local` and preserved across runs) + optional `GUEST_COOKIE_PREVIOUS_SECRET` for zero-downtime key rotation.

## Trusted Backend-Only RPCs (`service_role` only)

Owned by dedicated restricted role `omniguess_guest_definer` (`NOLOGIN`, `NOSUPERUSER`, `NOBYPASSRLS`):

1. `public.create_guest_session(p_token_hash text)`
2. `public.resolve_guest_session(p_token_hash text)` (read-only)
3. `public.renew_guest_session(p_token_hash text)` (atomic 30-day sliding update)
4. `public.revoke_guest_session(p_token_hash text)`
5. `public.convert_guest_session_to_user(p_token_hash text, p_user_id uuid)` (locks `guest_sessions` → `game_sessions` → `game_results`; preserves registered daily sessions on conflict; keeps `is_guest_origin = true` and `is_eligible_for_global = false` permanently)

`PUBLIC`, `anon`, and `authenticated` have zero `EXECUTE` privileges on all five RPCs (verified via SQL and local PostgREST HTTP `401`).

## Multi-Tab Behavior & Known Limitation

- Once established, the cookie is shared seamlessly across all tabs in the same browser profile.
- **First-request race**: If two brand-new tabs simultaneously issue their very first gameplay start request before any cookie is set, each tab can receive a separate guest identity until the first response cookie is stored.

## Future UI Decisions (Not Yet Implemented)

- Navbar Guest label after first game.
- Optional registration prompt after completing a round.
- Personal guest statistics panel.
