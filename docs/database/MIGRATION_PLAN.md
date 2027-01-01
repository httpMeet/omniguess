# Proposed Migration Plan (Phase 4C & 4D)

**Design only — no executable SQL migrations are created in Phase 4B/4B.1.**

> **Zero Unrestricted Window Rule**: Every exposed `public` table MUST have `ENABLE ROW LEVEL SECURITY`, `REVOKE ALL` defaults, and least-privilege policies/grants applied **inside the same migration that creates the table**. No table is ever left temporarily open between migrations.

## Applied Locally (Phase 4C.2)

- `supabase/migrations/20270101100711_create_foundation_schema.sql` — `private` schema, revoked client privileges, default privileges, and `private.set_updated_at()` trigger helper (`omniguess_definer` role deferred until Phase 4C.3/4D when `SECURITY DEFINER` RPCs are introduced).
- `supabase/migrations/20270101100712_create_identity_tables.sql` — `public.profiles` (RLS + column-level grants + case-insensitive unique index + `updated_at` trigger) and `private.guest_sessions` (SHA-256 `token_hash` format check, timestamp ordering checks, expiration index).
- `supabase/migrations/20270101102358_harden_identity_constraints.sql` _(Phase 4C.2.1)_ — Forward-only username hardening CHECK constraints (edge whitespace/tab/newline and embedded ASCII control character rejection, preserving ordinary internal spaces) plus explicit `REVOKE ALL ON FUNCTION private.set_updated_at() FROM PUBLIC, anon, authenticated`.

Verified via `supabase/tests/phase_4c2_identity.sql` (29/29 checks passed, rolled back cleanly).

## Applied Locally (Phase 4C.3)

- `supabase/migrations/20270101103017_create_catalog_references.sql` — `public.collections` (seeded idempotently with the 5 approved collections), `public.species`, `public.planets`, `public.colors`, and `public.abilities`, each with RLS enabled and explicit `SELECT`-only grants for `anon` and `authenticated`.
- `supabase/migrations/20270101103022_create_aliens_and_junctions.sql` — `public.aliens` (height consistency CHECK, `metadata` object CHECK, excluded from public column-level `SELECT`, advisory-locked `private.prevent_alien_base_cycle()` trigger, `updated_at` trigger), `public.alien_collections` (`FOR SHARE` trigger rejecting combined collections + `collections` trigger blocking `is_combined = true` with direct members), `public.alien_colors`, `public.alien_abilities`, and `public.alien_media` (RLS filtering to `is_spoiler_safe = true` and eligible parent alien).

Verified via `supabase/tests/phase_4c3_catalog.sql` (rolled back cleanly) and `supabase/tests/phase_4c3_concurrency.sh` (real two-connection tests for concurrent transformation cycles and concurrent combined-collection toggles vs membership inserts, cleaned up with `collections=5` and `0` rows in all other catalog tables).

## Applied Locally (Phase 4C.3.1)

- `supabase/migrations/20270101103650_harden_catalog_integrity.sql` — Forward-only hardening rejecting PostgreSQL numeric `NaN` in `public.aliens.height_cm`/`height_max_cm`, enforcing approved `public.alien_media` bucket/type/spoiler-safety combinations (`public-aliens` vs `private-spoilers`), validating relative `object_path` (no absolute/signed URLs or traversal segments), changing `alien_media.collection_id` FK from `ON DELETE SET NULL` to `ON DELETE RESTRICT`, and tightening `public.alien_media` RLS to also require `bucket = 'public-aliens'`, `media_type = 'portrait'`, and an available collection when `collection_id` is set.

Verified via expanded `supabase/tests/phase_4c3_catalog.sql` (exact constraint names/SQLSTATEs, rolled back cleanly) and refactored `supabase/tests/phase_4c3_concurrency.sh` (unique per-run ID fixtures, baseline check, lock-wait verification via `pg_stat_activity`, Scenarios A–E, and isolation probes for `READ COMMITTED`, `REPEATABLE READ`, and `SERIALIZABLE`).

## Applied Locally (Phase 4C.3.2)

- `supabase/migrations/20270101104230_enforce_catalog_mutation_isolation.sql` — Enforces `READ COMMITTED` transaction isolation (`SQLSTATE 0A000` / `feature_not_supported`) in `private.prevent_alien_base_cycle()`, `private.prevent_combined_collection_membership()`, and `private.prevent_collection_combined_with_members()` before acquiring locks or performing cross-row validation. Does not restrict `SELECT` queries, unrelated column updates, or other tables.

Verified via future-proof `supabase/tests/phase_4c3_catalog.sql` (named-table presence & RLS checks, rolled back cleanly) and 3 consecutive passing runs of `supabase/tests/phase_4c3_concurrency.sh` (single `mktemp -d` dir, FIFO-synchronized mandatory lock-wait checks, `0A000` enforcement assertions, invariant verification, and exact baseline match).

## Applied Locally (Phase 4C.4)

- `supabase/migrations/20270101105237_create_rules_revisions_and_hints.sql` — Creates `private.game_rule_versions` (seeded with approved v1 D2/D3 config, JSON validation helpers, immutability trigger, partial unique active index), `private.alien_hints` (type/format/path checks, default `is_enabled = false`), and `private.alien_dataset_revisions` (immutable attribute/hints JSONB snapshots, `UPDATE`/`DELETE` blocked).
- `supabase/migrations/20270101105240_create_daily_challenges.sql` — Creates `private.daily_challenge_batches` and `private.daily_challenges` (pins `rule_version` + `dataset_version`, validates collection membership against the immutable snapshot, supports Master Control without direct membership, blocks published mutation/deletion while allowing `batch_id` bookkeeping).

Verified via `supabase/tests/phase_4c4_rules_and_daily.sql` (sections A–F, rolled back cleanly) and `supabase/tests/phase_4c4_concurrency.sh` (disposable local DB replay of all 9 migrations, real parallel lock-wait tests for rule activation, duplicate challenge creation, and competing publish attempts).

## Applied Locally (Phase 4C.4.1)

- `supabase/migrations/20270101105816_harden_dataset_snapshot_integrity.sql` — Enforces exact 13-key canonical `attribute_snapshot` JSON contract (`{slug, role}` colors, unique slug arrays, `NUMERIC(6,2)` / `SMALLINT` range safety), adds `private.validate_dataset_revision_publication()` (`BEFORE INSERT`, `READ COMMITTED`, `FOR SHARE` locks, eligible alien + exact slug + full-set primary collection validation), and hardens Master Control checks in `private.validate_daily_challenge_integrity()` against combined collection slugs while remaining anchored to the pinned snapshot.

Verified via expanded `supabase/tests/phase_4c4_rules_and_daily.sql`, `supabase/tests/phase_4c4_concurrency.sh` (incl. Test 4 concurrent membership `DELETE` vs snapshot publication), and all prior identity/catalog regression suites.

## Applied Locally (Phase 4C.5)

- `supabase/migrations/20270101110334_fix_snapshot_membership_locking.sql` — Parent-row `FOR UPDATE` locking on `public.aliens` across `public.alien_collections` writes and `private.alien_dataset_revisions` publication (serializes concurrent membership `INSERT`, `UPDATE`, and `DELETE`).
- `supabase/migrations/20270101110335_create_game_sessions.sql` — `private.game_sessions` with 3-state ownership, immutable `is_guest_origin`, full 5-column composite FK to `private.daily_challenges`, composite dataset revision FK, lifecycle transition trigger, and partial unique/resume indexes.
- `supabase/migrations/20270101110336_create_game_guesses_and_hint_usage.sql` — `private.game_guesses` (pinned dataset validation, immutable `UPDATE`, `DELETE` allowed for 90-day retention) and `private.game_hint_usage` (optional nullable provenance `hint_id` FK; immutable `hints_snapshot` authoritative).
- `supabase/migrations/20270101110338_create_game_results_and_anonymization.sql` — `private.game_results` (`ON DELETE RESTRICT`, `final_score NOT NULL` validated against pinned rule bounds, global leaderboard index) and restricted `omniguess_definer` (`NOLOGIN`/`NOBYPASSRLS`) owning `BEFORE DELETE` anonymization triggers on `auth.users` and `private.guest_sessions`.
- `supabase/migrations/20270101110555_allow_hint_provenance_set_null.sql` — Allows clearing `game_hint_usage.hint_id` to `NULL` on editorial hint deletion (`ON DELETE SET NULL`).
- `supabase/migrations/20270101110618_fix_sql_greatest_least_constructs.sql` — Uses SQL `GREATEST`/`LEAST` constructs instead of `pg_catalog.greatest`/`least`.

Verified via `supabase/tests/phase_4c5_gameplay.sql` (sections A–H, rolled back cleanly), `supabase/tests/phase_4c5_concurrency.sh` (disposable DB replay of all 16 migrations, 7 real parallel lock-wait tests), and all prior regression suites. Final schema: **21 MVP tables** (`11 public`, `10 private`).

## Applied Locally (Phase 4C.5.1)

- `supabase/migrations/20270101111106_harden_gameplay_integrity.sql` — Atomically anonymizes both `game_sessions` and retained `game_results` on guest deletion (`UPDATE ... RETURNING` CTE), enforces the strict ownership transition matrix (verifying `guest_sessions.converted_user_id`), locks `game_sessions` `FOR UPDATE` inside guess/hint/result insert triggers, enforces pinned `hints_snapshot` & rule threshold enablement, validates exact `hints_revealed` count, blocks `is_eligible_for_global` promotion via `UPDATE`, and prevents decreasing `guess_count`, backward `last_activity_at`, and zero-guess wins/losses.
- `supabase/migrations/20270101111336_grant_definer_rule_bounds_read.sql` — Grants `omniguess_definer` narrow `SELECT (version, max_guesses)` on `private.game_rule_versions` (+ narrow RLS policy) required during anonymization trigger lifecycle checks.

Verified via expanded `supabase/tests/phase_4c5_gameplay.sql`, 3 consecutive **14/14** passing runs of `supabase/tests/phase_4c5_concurrency.sh` (replaying all 18 migrations in disposable local DBs), and all prior regression suites.

## Applied Locally (Phase 4D.1)

- `supabase/migrations/20270101112118_harden_security_audit_gaps.sql` — Enables deny-by-default RLS on `private.guest_sessions` (21/21 tables now RLS-enabled) and enforces result-to-session ownership synchronization on `private.game_results` `UPDATE`.

Verified via `supabase/tests/phase_4d1_security.sql` and live local PostgREST HTTP checks (see `docs/database/SECURITY_AUDIT.md`).

## Applied Locally (Phase 4D.2B)

- `supabase/migrations/20270101122425_create_guest_identity_rpcs.sql` — Adds `private.guest_sessions.revoked_at`, updates `private.trg_anonymize_deleted_user()` to retire converted guest credentials on account deletion, creates dedicated `omniguess_guest_definer` (`NOLOGIN`, `NOBYPASSRLS`), and installs 5 `service_role`-only guest RPCs (`create`, `resolve`, `renew`, `revoke`, `convert`).

Verified via `npm run test:guest`, `supabase/tests/phase_4d2b_guest_identity.sql`, updated two-way `supabase/tests/phase_4d1_security.sql` (28 functions, 29-column `omniguess_definer` allowlist), and local PostgREST HTTP `401` checks.

## Applied Locally (Phase 4D.2B.1)

- `supabase/migrations/20270101123257_harden_guest_rpcs_concurrency.sql` — Evaluates expiration using `pg_catalog.clock_timestamp()` after row locking in `renew_guest_session()` and `convert_guest_session_to_user()`, and handles concurrent daily creation races via subtransaction catching only `game_sessions_user_daily_uidx`.

Verified via 3 consecutive **9/9** passing runs of `supabase/tests/phase_4d2b_concurrency.sh` (replaying all 21 migrations) and full `anon`/`authenticated`/`service_role` local PostgREST HTTP matrix.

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
