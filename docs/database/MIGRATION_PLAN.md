# Proposed Migration Plan (Phase 4C & 4D)

**Design only — no executable SQL migrations are created in Phase 4B/4B.1.**

> **Zero Unrestricted Window Rule**: Every exposed `public` table MUST have `ENABLE ROW LEVEL SECURITY`, `REVOKE ALL` defaults, and least-privilege policies/grants applied **inside the same migration that creates the table**. No table is ever left temporarily open between migrations.

## Dependency-Ordered Migrations (`supabase/migrations/`)

1. **`0001_schemas_and_roles.sql`** — Create `private` schema, revoke default `anon`/`authenticated`/`PUBLIC` privileges on `private`, create restricted `omniguess_definer` role if needed, verify `pgcrypto`.
2. **`0002_user_management.sql`** — Create `public.profiles` (+ RLS & policies immediately), optional `public.user_preferences` (deferrable to Phase 11, + RLS immediately), `private.guest_sessions`, and `updated_at` trigger helper.
3. **`0003_catalog_references.sql`** — Create `public.collections`, `public.species`, `public.planets`, `public.colors`, `public.abilities` (each with RLS & read-only policies immediately). Seed the five collections matching frontend slugs.
4. **`0004_aliens_and_junctions.sql`** — Create `public.aliens` (height consistency CHECK + cycle-prevention trigger), `public.alien_collections` (trigger rejecting `is_combined = true`), `public.alien_colors`, `public.alien_abilities`, `public.alien_media` (each with RLS & least-privilege policies immediately).
5. **`0005_rules_revisions_hints_and_daily.sql`** — Create `private.game_rule_versions` (seed active v1 rule row with approved D2/D3 rules), `private.alien_dataset_revisions` (immutable trigger), `private.alien_hints` (`is_enabled DEFAULT false`), **`private.daily_challenge_batches`** (created BEFORE `daily_challenges`), and `private.daily_challenges` (with `UNIQUE (id, collection_id, target_alien_id)`).
6. **`0006_gameplay_and_results.sql`** — Create `private.game_sessions` (3-state ownership CHECK, mode CHECK, composite daily FK, partial unique indexes, `elapsed_ms BIGINT`), `private.game_guesses` (`guessed_alien_id` FK, `idempotency_key`), `private.game_hint_usage`, `private.game_results` (strict eligibility CHECK, `is_guest_origin`, `elapsed_ms BIGINT`), plus `BEFORE DELETE` anonymization triggers on `auth.users` and `private.guest_sessions`.
7. **`0007_rpcs_and_views.sql`** — Create narrowly scoped `SECURITY DEFINER` RPCs (`search_path = ''`, fully qualified names, revoked `PUBLIC`, explicit grants) and sanitized public leaderboard view(s).
8. **`0008_storage_buckets.sql`** — Configure `public-collections`, `public-aliens`, `public-sfx`, and private `private-spoilers` bucket policies.
9. **`0009_deferred_progression.sql` _(Phase 13)_** — Create `public.achievements`, `public.user_achievements` (with RLS immediately), and `private.user_streaks`.

## Verification & Rollback Strategy (Phase 4C–4E)

- **Local migration testing**: Run `supabase db reset` (or local Postgres replay) against an empty database to verify clean forward execution and idempotent seed scripts.
- **Rollback / recovery**: Write explicit down/remediation notes per migration; back up production prior to applying breaking schema changes; prefer additive expand-and-contract migrations.
- **Constraint verification**: Automated SQL tests asserting height CHECK rejections, Master Control junction rejection, circular `base_alien_id` rejection, daily composite FK mismatch rejection, 3-state ownership CHECK, and `is_eligible_for_global` CHECK.
- **Concurrency tests**: Simultaneous guess submissions, racing daily session creation, simultaneous hint reveal + round completion, and abandon vs complete races under row locks.
- **Authorization tests**: Assert `anon` and `authenticated` cannot query `private.*`, draft aliens, unreleased hints, other players' sessions, or `is_spoiler_safe = false` media; verify direct `auth.users` deletion triggers clean anonymization.
- **Generated database type timing**: Run Supabase CLI type generation into `src/types/database.ts` immediately after `0007_rpcs_and_views.sql` stabilizes, then wire `Database` into `src/lib/supabase/client.ts` and `src/lib/supabase/server.ts`.
