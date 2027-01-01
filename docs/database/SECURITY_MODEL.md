# Security Model, RLS & RPC Access Matrix

RLS controls **rows**, not individual columns. Secret columns (`target_alien_id`, unreleased `alien_hints.content`, future `daily_challenges`) live exclusively in the **unexposed `private` schema** and are never granted directly to `anon` or `authenticated`.

> **Critical PostgREST note**: Possessing `SUPABASE_SECRET_KEY` does **not** make an unexposed schema directly queryable through the standard Data API (`/rest/v1/`). All `private` schema access from Next.js Route Handlers flows through narrowly scoped `SECURITY DEFINER` RPC functions in an exposed schema (or a future direct PostgreSQL connection).

## Function Security Standards

- **Prefer `SECURITY INVOKER`** wherever standard RLS suffices (e.g., reading `public` catalog/profile rows).
- **For `SECURITY DEFINER` functions**:
  - `SET search_path = ''` (empty search path prevents hijacking).
  - Fully qualified names everywhere (`private.game_sessions`, `public.aliens`, `pg_catalog.now()`).
  - Owned by a restricted non-superuser role (`omniguess_definer`).
  - `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon, authenticated` immediately after creation **inside the same migration transaction** (also revoke any existing direct role grants).
  - **PostgreSQL limitation**: `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private REVOKE ALL ON FUNCTIONS` does **not** revoke PostgreSQL's built-in `PUBLIC` execute privilege on newly created functions (only global default privileges affect that, which we intentionally do not alter to preserve Supabase-managed permissions). Therefore every future internal or `SECURITY DEFINER` function MUST explicitly revoke from `PUBLIC, anon, authenticated` at creation time.
  - Explicit least-privilege `GRANT EXECUTE` only to approved roles (`service_role` for trusted backend, `authenticated` only where explicitly designed).
- **Separate trigger wrappers from reusable anonymization helpers**:
  - Trigger functions (`private.trg_anonymize_deleted_user()`, `private.trg_anonymize_deleted_guest()`) take **no declared arguments** and return `trigger`.
  - Reusable internal helpers (`private.anonymize_user_data(p_user_id UUID)`) remain inside the unexposed `private` schema unless explicitly required.
- **Never trust a client-supplied guest identity.** Guest identity is resolved strictly server-side from the `HttpOnly`, `Secure`, `SameSite=Lax` signed cookie hashed against `private.guest_sessions.token_hash`.

## RPC Access Matrix

| Function Name                   | Schema   | Caller Role                        | Execution Mode     | Ownership Validation                                     | Key Inputs                                                   | Safe Outputs                                                                        | Restricted Fields Never Exposed      |
| ------------------------------- | -------- | ---------------------------------- | ------------------ | -------------------------------------------------------- | ------------------------------------------------------------ | ----------------------------------------------------------------------------------- | ------------------------------------ |
| `public.get_collection_aliens`  | `public` | `anon`, `authenticated`            | `SECURITY INVOKER` | Public eligible rows only (`RLS`)                        | `p_collection_slug`                                          | Eligible alien id, slug, name, alt_names                                            | Draft/archived rows, hints, targets  |
| `public.get_leaderboard`        | `public` | `anon`, `authenticated`            | `SECURITY INVOKER` | Reads sanitized view (`is_eligible_for_global = true`)   | `p_collection_slug`, `p_period`, `p_limit`                   | Rank, username, score, guesses, hints, elapsed_ms                                   | `user_id`, guest rows, deleted users |
| `public.start_game_session`     | `public` | Trusted backend only               | `SECURITY DEFINER` | Verified `user_id` OR server-resolved `guest_session_id` | `p_user_id`, `p_guest_id`, `p_collection_slug`, `p_mode`     | `session_id`, `status`, `guess_count`, `started_at`, `guesses`                      | `target_alien_id`, future challenges |
| `public.submit_game_guess`      | `public` | Trusted backend only               | `SECURITY DEFINER` | Owner match + `FOR UPDATE` session lock                  | `p_session_id`, `p_owner`, `p_alien_id`, `p_idempotency_key` | `attempt_number`, `is_correct`, `comparison`, `status`, `target` (only if terminal) | `target_alien_id` while `active`     |
| `public.reveal_game_hint`       | `public` | Trusted backend only               | `SECURITY DEFINER` | Owner match + `FOR UPDATE` lock + `status = 'active'`    | `p_session_id`, `p_owner`, `p_hint_type`                     | `hint_type`, `content`, `revealed_at`                                               | Unreleased hints, target alien       |
| `public.abandon_game_session`   | `public` | Trusted backend only               | `SECURITY DEFINER` | Owner match + `FOR UPDATE` lock + `status = 'active'`    | `p_session_id`, `p_owner`                                    | `session_id`, `status = 'abandoned'`                                                | Unrevealed hints                     |
| `public.get_game_session`       | `public` | Trusted backend only               | `SECURITY DEFINER` | Owner match                                              | `p_session_id`, `p_owner`                                    | Session state, guesses, revealed hints, target (only if terminal)                   | `target_alien_id` while `active`     |
| `public.anonymize_deleted_user` | `public` | Internal trigger / trusted backend | `SECURITY DEFINER` | Executed inside `BEFORE DELETE` on `auth.users`          | `p_user_id`                                                  | Void                                                                                | N/A                                  |

## Role × Table Access Matrix

`R` = SELECT, `I` = INSERT, `U` = UPDATE, `D` = DELETE, `—` = Denied.
**RLS and restrictive grants MUST be enabled in the same migration that creates each exposed table** — no table is ever left temporarily unrestricted.

| Table                                              | Visitor (`anon`)                                        | Guest (via backend)  | Authenticated        | Trusted Backend      | Admin |
| -------------------------------------------------- | ------------------------------------------------------- | -------------------- | -------------------- | -------------------- | ----- |
| `public.profiles`                                  | Leaderboard view only                                   | View only            | R/U (own row)        | R/I/U/D              | Full  |
| `public.user_preferences` _(defer)_                | —                                                       | —                    | R/I/U (own row)      | R/I/U/D              | Full  |
| `public.collections`                               | R (`is_available = true`)                               | R                    | R                    | R                    | Full  |
| `public.species`, `planets`, `colors`, `abilities` | R                                                       | R                    | R                    | R                    | Full  |
| `public.aliens`                                    | R (`eligibility_status = 'eligible'`, excl. `metadata`) | R (excl. `metadata`) | R (excl. `metadata`) | R (incl. `metadata`) | Full  |
| `public.alien_collections`, `colors`, `abilities`  | R (eligible aliens)                                     | R                    | R                    | R                    | Full  |
| `public.alien_media`                               | R (`is_spoiler_safe = true`)                            | R                    | R                    | R (incl. private)    | Full  |
| `public.achievements` _(Ph 13)_                    | R (`is_active = true`)                                  | R                    | R                    | R                    | Full  |
| `public.user_achievements` _(Ph 13)_               | Public view                                             | View                 | R (own)              | R/I                  | Full  |
| All `private.*` tables                             | —                                                       | —                    | —                    | Via RPC only         | Full  |

## Storage Bucket Strategy

| Bucket               | Visibility | Contents                                                                                                                 |
| -------------------- | ---------- | ------------------------------------------------------------------------------------------------------------------------ |
| `public-collections` | Public     | Collection device artwork (original/supplied WebP).                                                                      |
| `public-aliens`      | Public     | Approved post-reveal alien portraits and safe thumbnails (`media_type = 'portrait'`, `is_spoiler_safe = true`).          |
| `public-sfx`         | Public     | Generic UI sound effects (not coupled to `alien_id`, never stored in `public.alien_media`).                              |
| `private-spoilers`   | Private    | Private portraits, silhouettes & transformation audio (`is_spoiler_safe = false`); signed URLs only after server unlock. |

## Catalog Concurrency & Transaction Isolation

Enforced at the database trigger level (`20270101104230_enforce_catalog_mutation_isolation.sql`) and verified across 3 consecutive runs of `supabase/tests/phase_4c3_concurrency.sh`:

- **`READ COMMITTED` (enforced, default)**: Supported for sensitive catalog mutations (`base_alien_id`, `alien_collections`, `collections.is_combined`). Advisory lock (`private.prevent_alien_base_cycle`) and `FOR SHARE` / `FOR UPDATE` row locks (`public.collections`) serialize conflicting mutations; cycles and invalid combined memberships are rejected with `check_violation` (`23514`).
- **`REPEATABLE READ` (intentionally unsupported, rejected with `0A000`)**: Trigger rejects sensitive mutations before acquiring locks or running cross-row checks so stale snapshots cannot bypass validation.
- **`SERIALIZABLE` (intentionally unsupported, rejected with `0A000`)**: Trigger rejects sensitive mutations before acquiring locks under the chosen MVP isolation strategy.
- **Unrestricted operations**: Ordinary `SELECT` queries, unrelated catalog column updates, alien inserts with `base_alien_id IS NULL`, profiles, guest sessions, and future gameplay operations are unaffected under all three isolation levels.
