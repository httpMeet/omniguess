# OmniGuess Database Architecture

Phase 4B defines the PostgreSQL and Supabase database architecture for OmniGuess (updated in Phase 4B.1 following independent technical review). **This is a design-only phase** — no SQL has been executed, no migrations have been generated, and no Supabase dashboard settings have been modified.

## Technology Stack

- **Database**: Supabase PostgreSQL
- **Access**: `@supabase/supabase-js` + `@supabase/ssr` via Next.js Route Handlers and Server Components
- **Auth**: Supabase Auth (**Google OAuth** for registered players + server-backed **guest access**; email authentication has not been approved)
- **Media**: Supabase Storage (public and restricted buckets)
- **Migrations**: Versioned SQL migrations (Phase 4C)
- **Validation**: Zod at all runtime trust boundaries
- **No ORM / No Express**: No Prisma, Drizzle, or separate backend service

## Approved Architectural Decisions

1. **Hybrid Primary Keys**: `UUID` for externally referenced or identity-sensitive entities (`profiles`, `guest_sessions`, `game_sessions`, `game_results`); `BIGINT GENERATED ALWAYS AS IDENTITY` for catalog and high-volume internal entities; composite keys for junction tables.
2. **Server-Backed Anonymous Guest Sessions**: Custom server-issued `private.guest_sessions` with `HttpOnly` signed cookies (recommended over Supabase Anonymous Auth — see [OPEN_DECISIONS.md](OPEN_DECISIONS.md) and [SECURITY_MODEL.md](SECURITY_MODEL.md)).
3. **Leaderboards Derived from Authoritative Results**: Derived from immutable `private.game_results` rows via restricted views/RPCs (no separate mutable leaderboard table).
4. **Supabase Storage for Media**: Zero binary blobs in PostgreSQL; database stores metadata and object paths only.
5. **Relational Attributes + Selective JSONB**: Frequently queried and compared attributes live in normalized relational tables (`species`, `planets`, `colors`, `abilities`, `collections`); `JSONB` is reserved for irregular editorial metadata and comparison snapshots.
6. **Anonymized Historical Results on Account Deletion**: Personal profile/identifying references are removed or nulled via transactional cleanup and a `BEFORE DELETE` safety trigger while non-identifying aggregate metrics remain intact; deleted users leave public rankings immediately.
7. **Supabase Dashboard for Initial Admin**: No custom admin CMS in MVP.
8. **Pre-Generated Daily Challenge Batches**: Rolling 30-day idempotent batches tracked in `private.daily_challenge_batches`.
9. **Resume Unfinished Games After Refresh**: Active `private.game_sessions` restore cleanly from server state.
10. **Separate Linked Transformation Variants**: Ultimate and variant transformations are individually guessable rows linked via `aliens.base_alien_id`.

## Schema Organization

| Schema    | Owner            | Exposure                 | Responsibility                                                                          |
| --------- | ---------------- | ------------------------ | --------------------------------------------------------------------------------------- |
| `auth`    | Supabase-managed | Internal                 | Authenticated identities (`auth.users`). Never modified directly.                       |
| `storage` | Supabase-managed | Managed via Storage API  | Media buckets and objects. Never store binaries in Postgres rows.                       |
| `public`  | OmniGuess        | PostgREST Data API + RLS | Profiles, preferences, public alien catalog, collections, media metadata, achievements. |
| `private` | OmniGuess        | **Not exposed** via API  | Secret answers, hints, guest sessions, daily targets, sessions, guesses, results.       |

### Why `private` Is Not Directly Exposed (and Access Architecture)

PostgREST exposes only schemas explicitly configured in Supabase API settings. Possessing a server secret key (`SUPABASE_SECRET_KEY`) does **not** automatically make an unexposed schema directly queryable through the standard Data API (`/rest/v1/`).

Trusted Next.js Route Handlers interact with `private` through **narrowly scoped `SECURITY DEFINER` RPC functions** placed in an exposed schema (see full RPC Access Matrix in [SECURITY_MODEL.md](SECURITY_MODEL.md)):

- `SET search_path = ''` with fully qualified object references (`private.*`, `public.*`).
- Restricted non-superuser owning role.
- `REVOKE ALL ON FUNCTION ... FROM PUBLIC` and explicit least-privilege `GRANT EXECUTE`.
- Optional future alternative: direct PostgreSQL connection from server runtime if needed later (trade-off: connection pooling complexity vs direct SQL access).

## Table Inventory (`24` Total Planned Entities)

## Table Inventory (`25` Total Planned Entities)

### Initial MVP (`21` tables)

- **`public` (11)**: `profiles`, `collections`, `species`, `planets`, `colors`, `abilities`, `aliens`, `alien_collections`, `alien_colors`, `alien_abilities`, `alien_media`
- **`private` (10)**: `guest_sessions`, `game_rule_versions`, `alien_dataset_revisions`, `alien_hints`, `daily_challenge_batches`, `daily_challenges`, `game_sessions`, `game_guesses`, `game_hint_usage`, `game_results`

### Deferred (`4` tables)

- **`public.user_preferences`** _(Phase 11 — authenticated preference sync; guests use `localStorage`)_
- **`public.achievements`**, **`public.user_achievements`** _(Phase 13)_
- **`private.user_streaks`** _(Phase 13 — MVP derives streaks directly from `private.game_results`)_

## Dataset Revision Strategy

`private.alien_dataset_revisions` stores an immutable `JSONB` attribute & hint snapshot keyed by `(dataset_version, alien_id)` whenever a dataset version is published. Existing `daily_challenges` and `game_sessions` pin their `dataset_version`, guaranteeing that target attributes, guessed alien attributes, comparison snapshots, and hints remain consistent even after later catalog edits. _Trade-off_: modest extra storage per revision in exchange for reproducible historical feedback.

## Document Index

- [DATA_DICTIONARY.md](DATA_DICTIONARY.md) — Complete column-level schema definitions, types, constraints, defaults, and security classifications.
- [ER_DIAGRAM.md](ER_DIAGRAM.md) — Validated Mermaid ER diagrams split by domain.
- [RELATIONSHIPS.md](RELATIONSHIPS.md) — Cardinality, composite/standard foreign keys, `ON DELETE` behaviors, and anonymization triggers.
- [SECURITY_MODEL.md](SECURITY_MODEL.md) — Role access matrix, RPC access matrix, RLS-at-creation rule, and Storage buckets.
- [GAME_LIFECYCLE.md](GAME_LIFECYCLE.md) — State machine, 13-step idempotent guess sequence, locking, and batch generation.
- [INDEX_STRATEGY.md](INDEX_STRATEGY.md) — Query-driven indexes, composite ordering, and `BIGINT` JSON serialization.
- [MIGRATION_PLAN.md](MIGRATION_PLAN.md) — Secure dependency-ordered migration plan, testing, and rollback strategy.
- [OPEN_DECISIONS.md](OPEN_DECISIONS.md) — Structural fixes vs unresolved product decisions (`D1–D12`).
