# Data Dictionary

Complete logical specification for all **24 planned tables** (`19` core MVP, `2` early-deferrable, `3` Phase 13 deferred).

- **Security Classifications**: `Public Read`, `Owner Only`, `Private Server`, `Admin Only`.
- **Units**: Heights in centimeters (`NUMERIC(6,2)`). Timestamps in UTC (`TIMESTAMPTZ`). Elapsed time in milliseconds (`BIGINT`).

---

## 1. User Management (`public` & `private`)

### `public.profiles` _(Core MVP — Owner Only / Public Leaderboard Display)_

Public-safe profile for Google-authenticated users. Linked 1:1 to `auth.users`.

| Column       | Type          | Null | Default | Constraints / Notes                             |
| ------------ | ------------- | ---- | ------- | ----------------------------------------------- |
| `id`         | `UUID`        | NO   | —       | **PK**, FK → `auth.users(id) ON DELETE CASCADE` |
| `username`   | `TEXT`        | NO   | —       | **UNIQUE** (`lower(username)`), `3..24` chars   |
| `avatar_url` | `TEXT`        | YES  | `NULL`  | Optional URL (no binary data)                   |
| `created_at` | `TIMESTAMPTZ` | NO   | `now()` |                                                 |
| `updated_at` | `TIMESTAMPTZ` | NO   | `now()` | Maintained by trigger in Phase 4C               |

### `public.user_preferences` _(Deferrable to Phase 11 — Owner Only)_

Synced display and accessibility preferences for authenticated users. Guests use `localStorage`.

| Column          | Type          | Null | Default | Constraints / Notes                                  |
| --------------- | ------------- | ---- | ------- | ---------------------------------------------------- |
| `user_id`       | `UUID`        | NO   | —       | **PK**, FK → `public.profiles(id) ON DELETE CASCADE` |
| `theme_id`      | `TEXT`        | YES  | `NULL`  | `NULL` = automatic; CHECK in valid theme IDs         |
| `particles`     | `BOOLEAN`     | NO   | `true`  |                                                      |
| `grid`          | `BOOLEAN`     | NO   | `true`  |                                                      |
| `glow`          | `BOOLEAN`     | NO   | `true`  |                                                      |
| `reduce_motion` | `BOOLEAN`     | NO   | `false` |                                                      |
| `updated_at`    | `TIMESTAMPTZ` | NO   | `now()` |                                                      |

### `private.guest_sessions` _(Core MVP — Private Server)_

Custom server-issued anonymous guest identities backed by an `HttpOnly`, `SameSite=Lax`, `Secure` signed cookie. Clients never supply raw `guest_session_id` values directly.

| Column              | Type          | Null | Default             | Constraints / Notes                                 |
| ------------------- | ------------- | ---- | ------------------- | --------------------------------------------------- |
| `id`                | `UUID`        | NO   | `gen_random_uuid()` | **PK**                                              |
| `token_hash`        | `TEXT`        | NO   | —                   | **UNIQUE** SHA-256 hash of opaque cookie token      |
| `created_at`        | `TIMESTAMPTZ` | NO   | `now()`             |                                                     |
| `last_seen_at`      | `TIMESTAMPTZ` | NO   | `now()`             | Updated on activity for TTL cleanup                 |
| `expires_at`        | `TIMESTAMPTZ` | NO   | —                   | CHECK `expires_at > created_at`                     |
| `converted_user_id` | `UUID`        | YES  | `NULL`              | FK → `auth.users(id) ON DELETE SET NULL` (Phase 11) |

---

## 2. Alien Catalog (`public`)

### `public.collections` _(Core MVP — Public Read)_

Matches existing frontend slugs (`classic`, `alien-force`, `ultimate-alien`, `omniverse`, `master-control`).

| Column          | Type          | Null | Default    | Constraints / Notes                                           |
| --------------- | ------------- | ---- | ---------- | ------------------------------------------------------------- |
| `id`            | `BIGINT`      | NO   | `IDENTITY` | **PK** (`GENERATED ALWAYS AS IDENTITY`)                       |
| `slug`          | `TEXT`        | NO   | —          | **UNIQUE**, kebab-case CHECK                                  |
| `name`          | `TEXT`        | NO   | —          |                                                               |
| `description`   | `TEXT`        | NO   | —          |                                                               |
| `theme_id`      | `TEXT`        | NO   | —          | Matches frontend `ThemeId`                                    |
| `release_year`  | `SMALLINT`    | YES  | `NULL`     | `NULL` for combined collection (`All Eras`)                   |
| `artwork_path`  | `TEXT`        | YES  | `NULL`     | Public Storage path (`public-collections`) or static web path |
| `display_order` | `SMALLINT`    | NO   | —          | **UNIQUE**                                                    |
| `is_combined`   | `BOOLEAN`     | NO   | `false`    | `true` only for `master-control`                              |
| `is_available`  | `BOOLEAN`     | NO   | `true`     | Unavailable collections reject new rounds                     |
| `created_at`    | `TIMESTAMPTZ` | NO   | `now()`    |                                                               |

### `public.species` _(Core MVP — Public Read)_

`id` (`BIGINT PK IDENTITY`), `slug` (`TEXT UNIQUE NOT NULL`), `name` (`TEXT UNIQUE NOT NULL`), `description` (`TEXT NULL`).

### `public.planets` _(Core MVP — Public Read)_

`id` (`BIGINT PK IDENTITY`), `slug` (`TEXT UNIQUE NOT NULL`), `name` (`TEXT UNIQUE NOT NULL`), `description` (`TEXT NULL`).

### `public.colors` _(Core MVP — Public Read)_

`id` (`BIGINT PK IDENTITY`), `slug` (`TEXT UNIQUE NOT NULL`), `name` (`TEXT UNIQUE NOT NULL`), `hex` (`TEXT NULL CHECK ^#[0-9A-Fa-f]{6}$`).

### `public.abilities` _(Core MVP — Public Read)_

`id` (`BIGINT PK IDENTITY`), `slug` (`TEXT UNIQUE NOT NULL`), `name` (`TEXT UNIQUE NOT NULL`), `category` (`TEXT NULL`), `description` (`TEXT NULL`).

### `public.aliens` _(Core MVP — Public Read for `eligibility_status = 'eligible'`)_

| Column                           | Type           | Null | Default       | Constraints / Notes                                                      |
| -------------------------------- | -------------- | ---- | ------------- | ------------------------------------------------------------------------ |
| `id`                             | `BIGINT`       | NO   | `IDENTITY`    | **PK**                                                                   |
| `slug`                           | `TEXT`         | NO   | —             | **UNIQUE**                                                               |
| `display_name`                   | `TEXT`         | NO   | —             |                                                                          |
| `alt_names`                      | `TEXT[]`       | NO   | `'{}'`        | Aliases for search                                                       |
| `species_id`                     | `BIGINT`       | YES  | `NULL`        | FK → `public.species(id) ON DELETE RESTRICT`                             |
| `home_planet_id`                 | `BIGINT`       | YES  | `NULL`        | FK → `public.planets(id) ON DELETE RESTRICT`                             |
| `first_appearance_collection_id` | `BIGINT`       | YES  | `NULL`        | FK → `public.collections(id) ON DELETE RESTRICT`                         |
| `base_alien_id`                  | `BIGINT`       | YES  | `NULL`        | FK → `public.aliens(id) ON DELETE RESTRICT`; CHECK `base_alien_id <> id` |
| `transformation_type`            | `TEXT`         | NO   | `'standard'`  | CHECK IN `('standard', 'ultimate', 'fusion', 'variant')`                 |
| `height_cm`                      | `NUMERIC(6,2)` | YES  | `NULL`        | CHECK `height_cm > 0` AND `height_cm <> 'NaN'::numeric`                  |
| `height_max_cm`                  | `NUMERIC(6,2)` | YES  | `NULL`        | CHECK `height_max_cm >= height_cm` AND `height_max_cm <> 'NaN'::numeric` |
| `height_status`                  | `TEXT`         | NO   | `'unknown'`   | **Consistency CHECK** (see below)                                        |
| `arm_count`                      | `SMALLINT`     | YES  | `NULL`        | CHECK `arm_count >= 0`; `NULL` when unknown                              |
| `can_fly`                        | `BOOLEAN`      | YES  | `NULL`        | `NULL` when unknown                                                      |
| `description`                    | `TEXT`         | YES  | `NULL`        | Editorial summary (post-round)                                           |
| `metadata`                       | `JSONB`        | NO   | `'{}'::jsonb` | Selective irregular metadata (fun facts, source notes)                   |
| `eligibility_status`             | `TEXT`         | NO   | `'draft'`     | CHECK IN `('draft', 'eligible', 'archived')`                             |
| `dataset_version`                | `INTEGER`      | NO   | `1`           | Incremented on verified dataset attribute changes                        |
| `created_at`                     | `TIMESTAMPTZ`  | NO   | `now()`       |                                                                          |
| `updated_at`                     | `TIMESTAMPTZ`  | NO   | `now()`       |                                                                          |

**Height consistency CHECK constraint**:

```text
(height_status = 'exact'    AND height_cm IS NOT NULL AND height_max_cm IS NULL)
OR
(height_status = 'variable' AND height_cm IS NOT NULL AND height_max_cm IS NOT NULL AND height_max_cm >= height_cm)
OR
(height_status = 'unknown'  AND height_cm IS NULL     AND height_max_cm IS NULL)
```

**Cycle prevention**: `CHECK (base_alien_id <> id)` blocks self-loops; Phase 4C adds a `BEFORE INSERT OR UPDATE` trigger rejecting multi-hop ancestor cycles.

### `public.alien_collections` _(Core MVP — Public Read)_

Many-to-many appearance link between aliens and **primary collections only** (`is_combined = false`, enforced by a `BEFORE INSERT OR UPDATE` trigger rejecting `master-control`).

| Column             | Type     | Null | Default | Constraints / Notes                                     |
| ------------------ | -------- | ---- | ------- | ------------------------------------------------------- |
| `alien_id`         | `BIGINT` | NO   | —       | **PK**, FK → `public.aliens(id) ON DELETE CASCADE`      |
| `collection_id`    | `BIGINT` | NO   | —       | **PK**, FK → `public.collections(id) ON DELETE CASCADE` |
| `appearance_notes` | `TEXT`   | YES  | `NULL`  | Series-specific appearance differences                  |

### `public.alien_colors` _(Core MVP — Public Read)_

`alien_id` (`BIGINT PK FK → public.aliens ON DELETE CASCADE`), `color_id` (`BIGINT PK FK → public.colors ON DELETE RESTRICT`), `role` (`TEXT CHECK IN ('primary', 'secondary', 'accent')`).

### `public.alien_abilities` _(Core MVP — Public Read)_

`alien_id` (`BIGINT PK FK → public.aliens ON DELETE CASCADE`), `ability_id` (`BIGINT PK FK → public.abilities ON DELETE RESTRICT`).

### `public.alien_media` _(Core MVP — Public Read where `is_spoiler_safe = true`)_

Metadata referencing Supabase Storage objects (never stores binary blobs). Generic UI sound effects (`sfx`) live in the static/public `public-sfx` bucket and are **not** stored in `alien_media`.

| Column            | Type          | Null | Default    | Constraints / Notes                                                                   |
| ----------------- | ------------- | ---- | ---------- | ------------------------------------------------------------------------------------- |
| `id`              | `BIGINT`      | NO   | `IDENTITY` | **PK**                                                                                |
| `alien_id`        | `BIGINT`      | NO   | —          | FK → `public.aliens(id) ON DELETE CASCADE`                                            |
| `collection_id`   | `BIGINT`      | YES  | `NULL`     | FK → `public.collections(id) ON DELETE RESTRICT` (prevents publishing hidden media)   |
| `media_type`      | `TEXT`        | NO   | —          | CHECK IN `('portrait', 'silhouette', 'transformation_audio')`                         |
| `bucket`          | `TEXT`        | NO   | —          | CHECK IN `('public-aliens', 'private-spoilers')`                                      |
| `object_path`     | `TEXT`        | NO   | —          | **UNIQUE** `(bucket, object_path)`; relative path only (no URLs, `?`, `#`, `..`)      |
| `mime_type`       | `TEXT`        | NO   | —          |                                                                                       |
| `attribution`     | `TEXT`        | YES  | `NULL`     | Source credit & license metadata                                                      |
| `is_spoiler_safe` | `BOOLEAN`     | NO   | `false`    | `true` ONLY for `public-aliens` + `portrait`; `false` required for `private-spoilers` |
| `created_at`      | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                       |

---

## 3. Private Gameplay & Rules (`private` — Not Exposed via PostgREST)

### `private.game_rule_versions` _(Core MVP — Private Server)_

Single source of truth for configurable round rules (`max_guesses`, hint thresholds, future scoring config).

| Column            | Type          | Null | Default    | Constraints / Notes                                                                                      |
| ----------------- | ------------- | ---- | ---------- | -------------------------------------------------------------------------------------------------------- |
| `version`         | `INTEGER`     | NO   | `IDENTITY` | **PK**                                                                                                   |
| `max_guesses`     | `SMALLINT`    | NO   | `10`       | CHECK `max_guesses BETWEEN 1 AND 50` (MVP = `10`)                                                        |
| `hint_thresholds` | `JSONB`       | NO   | —          | Approved D2 (`small`: 3, `detailed`: 5, `silhouette`: 7, `first_letter`: 9); `null` disables a hint type |
| `scoring_config`  | `JSONB`       | NO   | —          | Approved D3 (`1000`, `-70`, hints `50/75/100/125`, bonus `250`, loss `0`, clamp `0..1250`)               |
| `is_active`       | `BOOLEAN`     | NO   | `false`    | Partial UNIQUE index allows at most one active row                                                       |
| `created_at`      | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                                          |

> **Guess limit rule**: Active enforcement reads `max_guesses` from the session's pinned `rule_version` row inside the guess transaction so editing rule versions never retroactively breaks in-progress rounds. Table CHECK constraints guard sane non-negative bounds (`attempt_number >= 1 AND attempt_number <= 50`).

### `private.alien_dataset_revisions` _(Initial MVP — Private Server)_

Immutable snapshot of every eligible alien's comparable attributes and hints for a published `dataset_version`. Guarantees existing rounds and daily challenges produce consistent comparisons even after catalog edits.

| Column               | Type          | Null | Default | Constraints / Notes                                                             |
| -------------------- | ------------- | ---- | ------- | ------------------------------------------------------------------------------- |
| `dataset_version`    | `INTEGER`     | NO   | —       | **PK**                                                                          |
| `alien_id`           | `BIGINT`      | NO   | —       | **PK**, FK → `public.aliens(id) ON DELETE RESTRICT`                             |
| `attribute_snapshot` | `JSONB`       | NO   | —       | Immutable species, planet, colors, height, arms, flight, abilities, collections |
| `hints_snapshot`     | `JSONB`       | NO   | —       | Immutable hint payloads keyed by `hint_type`                                    |
| `published_at`       | `TIMESTAMPTZ` | NO   | `now()` | Rows are immutable (`BEFORE UPDATE/DELETE` blocked)                             |

**Canonical `attribute_snapshot` contract (exact 13 keys, enforced by `private.is_valid_attribute_snapshot`)**:

```json
{
  "slug": "test-alpha",
  "display_name": "Test Alpha",
  "species": "test-species",
  "home_planet": "test-planet",
  "colors": [
    { "slug": "green", "role": "primary" },
    { "slug": "black", "role": "secondary" }
  ],
  "height_status": "exact",
  "height_cm": 185,
  "height_max_cm": null,
  "arm_count": 2,
  "can_fly": false,
  "abilities": ["energy-absorption"],
  "transformation_type": "standard",
  "collections": ["classic", "alien-force"]
}
```

- Unknown optional attributes (`species`, `home_planet`, `height_cm`, `height_max_cm`, `arm_count`, `can_fly`) use JSON `null` — missing keys and extra unsupported keys are rejected.
- `private.validate_dataset_revision_publication()` (`BEFORE INSERT`, `READ COMMITTED`) enforces alien existence, `eligibility_status = 'eligible'`, exact `slug` match, and exact **full-set** primary collection membership (`is_combined = false`) against locked live catalog rows. Aliens with zero primary memberships publish with `collections: []` and cannot qualify for primary or Master Control daily challenges.

### `private.alien_hints` _(Initial MVP — Private Server)_

| Column       | Type          | Null | Default    | Constraints / Notes                                                                                  |
| ------------ | ------------- | ---- | ---------- | ---------------------------------------------------------------------------------------------------- |
| `id`         | `BIGINT`      | NO   | `IDENTITY` | **PK**                                                                                               |
| `alien_id`   | `BIGINT`      | NO   | —          | FK → `public.aliens(id) ON DELETE CASCADE`                                                           |
| `hint_type`  | `TEXT`        | NO   | —          | **UNIQUE** `(alien_id, hint_type)`; CHECK IN `('small', 'detailed', 'silhouette', 'first_letter')`   |
| `content`    | `TEXT`        | NO   | —          | Hint text or opaque restricted media path                                                            |
| `is_enabled` | `BOOLEAN`     | NO   | `false`    | Rule-version hint availability is enforced inside the trusted RPC transaction (no cross-table CHECK) |
| `created_at` | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                                      |

### `private.daily_challenge_batches` _(Initial MVP — Private Server)_

Created **before** `private.daily_challenges` to satisfy the FK dependency.
`id` (`BIGINT PK IDENTITY`), `start_date_utc` (`DATE`), `end_date_utc` (`DATE >= start_date_utc`), `generated_count` (`INTEGER DEFAULT 0`), `status` (`TEXT CHECK IN ('pending', 'completed', 'partial', 'failed')`), `error_summary` (`TEXT NULL`), `created_at` (`TIMESTAMPTZ`).

### `private.daily_challenges` _(Core MVP — Private Server)_

| Column            | Type          | Null | Default    | Constraints / Notes                                                                                        |
| ----------------- | ------------- | ---- | ---------- | ---------------------------------------------------------------------------------------------------------- |
| `id`              | `BIGINT`      | NO   | `IDENTITY` | **PK**                                                                                                     |
| `collection_id`   | `BIGINT`      | NO   | —          | FK → `public.collections(id) ON DELETE RESTRICT`                                                           |
| `challenge_date`  | `DATE`        | NO   | —          | UTC date; **UNIQUE** `(collection_id, challenge_date)`                                                     |
| `target_alien_id` | `BIGINT`      | NO   | —          | FK → `public.aliens(id) ON DELETE RESTRICT`                                                                |
| `dataset_version` | `INTEGER`     | NO   | —          | Composite FK `(dataset_version, target_alien_id)` → `private.alien_dataset_revisions` `ON DELETE RESTRICT` |
| `rule_version`    | `INTEGER`     | NO   | —          | FK → `private.game_rule_versions(version) ON DELETE RESTRICT`                                              |
| `batch_id`        | `BIGINT`      | YES  | `NULL`     | FK → `private.daily_challenge_batches(id) ON DELETE SET NULL`                                              |
| `is_published`    | `BOOLEAN`     | NO   | `true`     | Published rows are immutable (only `batch_id` bookkeeping allowed)                                         |
| `created_at`      | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                                            |

**Composite integrity constraints**:

- `UNIQUE (id, collection_id, target_alien_id)` (existing composite FK support).
- `UNIQUE (id, collection_id, target_alien_id, dataset_version, rule_version)` (future `private.game_sessions` composite FK guaranteeing challenge, collection, target, dataset version, and rule version cannot diverge).

### `private.game_sessions` _(Core MVP — Private Server)_

| Column               | Type          | Null | Default             | Constraints / Notes                                                            |
| -------------------- | ------------- | ---- | ------------------- | ------------------------------------------------------------------------------ |
| `id`                 | `UUID`        | NO   | `gen_random_uuid()` | **PK**                                                                         |
| `user_id`            | `UUID`        | YES  | `NULL`              | FK → `auth.users(id) ON DELETE SET NULL`                                       |
| `guest_session_id`   | `UUID`        | YES  | `NULL`              | FK → `private.guest_sessions(id) ON DELETE SET NULL`                           |
| `is_anonymized`      | `BOOLEAN`     | NO   | `false`             | **Exact 3-state ownership CHECK** (see below)                                  |
| `is_guest_origin`    | `BOOLEAN`     | NO   | `false`             | Immutable flag preventing guest rounds from becoming globally competitive      |
| `collection_id`      | `BIGINT`      | NO   | —                   | FK → `public.collections(id) ON DELETE RESTRICT`                               |
| `mode`               | `TEXT`        | NO   | —                   | CHECK IN `('daily', 'unlimited')`                                              |
| `daily_challenge_id` | `BIGINT`      | YES  | `NULL`              | **Mode CHECK** + **Composite FK** (see below)                                  |
| `target_alien_id`    | `BIGINT`      | NO   | —                   | **Secret**; FK → `public.aliens(id) ON DELETE RESTRICT`                        |
| `rule_version`       | `INTEGER`     | NO   | —                   | FK → `private.game_rule_versions(version) ON DELETE RESTRICT`                  |
| `dataset_version`    | `INTEGER`     | NO   | `1`                 | Pinned target dataset revision at round start                                  |
| `status`             | `TEXT`        | NO   | `'active'`          | CHECK IN `('active', 'won', 'lost', 'abandoned', 'expired')`                   |
| `guess_count`        | `SMALLINT`    | NO   | `0`                 | CHECK `guess_count BETWEEN 0 AND 50` (RPC enforces `rule_version.max_guesses`) |
| `started_at`         | `TIMESTAMPTZ` | NO   | `now()`             | Server-authoritative stopwatch start                                           |
| `last_activity_at`   | `TIMESTAMPTZ` | NO   | `now()`             | Updated ONLY on real gameplay actions (guess/hint), never passive refresh      |
| `completed_at`       | `TIMESTAMPTZ` | YES  | `NULL`              | CHECK `(status = 'active') = (completed_at IS NULL)`                           |
| `elapsed_ms`         | `BIGINT`      | YES  | `NULL`              | CHECK `elapsed_ms >= 0`; server-computed at completion                         |

**Mandatory integrity constraints on `private.game_sessions`**:

1. **Exactly 3 ownership states**:
   ```text
   (is_anonymized = false AND user_id IS NOT NULL AND guest_session_id IS NULL)   -- Registered
   OR
   (is_anonymized = false AND user_id IS NULL     AND guest_session_id IS NOT NULL) -- Guest
   OR
   (is_anonymized = true  AND user_id IS NULL     AND guest_session_id IS NULL)   -- Anonymized
   ```
2. **Daily vs Unlimited mode integrity**:
   ```text
   CHECK ((mode = 'daily') = (daily_challenge_id IS NOT NULL))
   ```
3. **Daily collection & target match (Composite Foreign Key)**:
   ```text
   FOREIGN KEY (daily_challenge_id, collection_id, target_alien_id)
     REFERENCES private.daily_challenges(id, collection_id, target_alien_id)
     ON DELETE RESTRICT
   ```
   Under PostgreSQL `MATCH SIMPLE` semantics, when `daily_challenge_id IS NULL` (unlimited mode) the FK is skipped cleanly; when `daily_challenge_id IS NOT NULL` (daily mode), **both `collection_id` and `target_alien_id` must match the exact `daily_challenges` row**.
4. **One daily session per player per challenge** (partial unique indexes avoid NULL uniqueness pitfalls):
   - `UNIQUE (user_id, daily_challenge_id) WHERE user_id IS NOT NULL AND mode = 'daily'`
   - `UNIQUE (guest_session_id, daily_challenge_id) WHERE guest_session_id IS NOT NULL AND mode = 'daily'`

### `private.game_guesses` _(Core MVP — Private Server)_

| Column                | Type          | Null | Default    | Constraints / Notes                                                                      |
| --------------------- | ------------- | ---- | ---------- | ---------------------------------------------------------------------------------------- |
| `id`                  | `BIGINT`      | NO   | `IDENTITY` | **PK** (serialize as `string` in JSON)                                                   |
| `session_id`          | `UUID`        | NO   | —          | FK → `private.game_sessions(id) ON DELETE CASCADE`                                       |
| `guessed_alien_id`    | `BIGINT`      | NO   | —          | **UNIQUE** `(session_id, guessed_alien_id)`; FK → `public.aliens(id) ON DELETE RESTRICT` |
| `attempt_number`      | `SMALLINT`    | NO   | —          | **UNIQUE** `(session_id, attempt_number)`; CHECK `1..50`                                 |
| `is_correct`          | `BOOLEAN`     | NO   | —          | Computed server-side                                                                     |
| `comparison_snapshot` | `JSONB`       | NO   | —          | Self-contained attribute snapshot (immune to later catalog edits)                        |
| `response_snapshot`   | `JSONB`       | NO   | —          | Exact safe response payload returned at submission (prevents leaking later win on retry) |
| `idempotency_key`     | `UUID`        | YES  | `NULL`     | **UNIQUE** `(session_id, idempotency_key)` where NOT NULL                                |
| `submitted_at`        | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                          |

### `private.game_hint_usage` _(Core MVP — Private Server)_

| Column        | Type          | Null | Default    | Constraints / Notes                                                                                       |
| ------------- | ------------- | ---- | ---------- | --------------------------------------------------------------------------------------------------------- |
| `id`          | `BIGINT`      | NO   | `IDENTITY` | **PK** (serialize as `string` in JSON)                                                                    |
| `session_id`  | `UUID`        | NO   | —          | FK → `private.game_sessions(id) ON DELETE CASCADE`                                                        |
| `hint_id`     | `BIGINT`      | YES  | `NULL`     | Optional provenance FK → `private.alien_hints(id) ON DELETE SET NULL` (`hints_snapshot` is authoritative) |
| `hint_type`   | `TEXT`        | NO   | —          | **UNIQUE** `(session_id, hint_type)` (at most once per hint per round)                                    |
| `revealed_at` | `TIMESTAMPTZ` | NO   | `now()`    |                                                                                                           |

### `private.game_results` _(Core MVP — Private Server)_

Immutable completed round statistics separated from mutable identity/anonymization columns (`user_id`, `is_anonymized`, `is_eligible_for_global`).

| Column                   | Type          | Null | Default             | Constraints / Notes                                                      |
| ------------------------ | ------------- | ---- | ------------------- | ------------------------------------------------------------------------ |
| `id`                     | `UUID`        | NO   | `gen_random_uuid()` | **PK**                                                                   |
| `session_id`             | `UUID`        | NO   | —                   | **UNIQUE**, FK → `private.game_sessions(id) ON DELETE RESTRICT`          |
| `user_id`                | `UUID`        | YES  | `NULL`              | Mutable on anonymization only; FK → `auth.users(id) ON DELETE SET NULL`  |
| `is_anonymized`          | `BOOLEAN`     | NO   | `false`             | Mutable on anonymization only                                            |
| `is_guest_origin`        | `BOOLEAN`     | NO   | `false`             | Immutable; copied from `game_sessions.is_guest_origin`                   |
| `is_eligible_for_global` | `BOOLEAN`     | NO   | `false`             | **Strict eligibility CHECK** (see below)                                 |
| `collection_id`          | `BIGINT`      | NO   | —                   | Immutable; FK → `public.collections(id) ON DELETE RESTRICT`              |
| `mode`                   | `TEXT`        | NO   | —                   | Immutable; CHECK IN `('daily', 'unlimited')`                             |
| `challenge_date`         | `DATE`        | YES  | `NULL`              | Immutable; UTC date for daily challenges                                 |
| `is_won`                 | `BOOLEAN`     | NO   | —                   | Immutable                                                                |
| `guesses_used`           | `SMALLINT`    | NO   | —                   | Immutable; CHECK `guesses_used >= 1 AND guesses_used <= 50`              |
| `hints_revealed`         | `SMALLINT`    | NO   | `0`                 | Immutable; CHECK `hints_revealed >= 0`                                   |
| `elapsed_ms`             | `BIGINT`      | NO   | —                   | Immutable; CHECK `elapsed_ms >= 0`                                       |
| `final_score`            | `INTEGER`     | NO   | —                   | Immutable; validated against pinned `rule_version.scoring_config`        |
| `rule_version`           | `INTEGER`     | NO   | —                   | Immutable; FK → `private.game_rule_versions(version) ON DELETE RESTRICT` |
| `completed_at`           | `TIMESTAMPTZ` | NO   | `now()`             | Immutable                                                                |

**Strict global eligibility CHECK**:

```text
is_eligible_for_global = false
OR (
  user_id IS NOT NULL
  AND is_anonymized = false
  AND is_guest_origin = false
  AND mode = 'daily'
  AND is_won = true
  AND final_score IS NOT NULL
  AND challenge_date IS NOT NULL
)
```

---

## 4. Deferred Progression Tables (Phase 13)

- **`public.achievements`**: `id` (`BIGINT PK`), `slug` (`TEXT UNIQUE`), `name` (`TEXT`), `description` (`TEXT`), `icon_key` (`TEXT`), `criteria` (`JSONB`), `is_active` (`BOOLEAN`), `created_at` (`TIMESTAMPTZ`).
- **`public.user_achievements`**: `user_id` (`UUID PK FK → public.profiles.id ON DELETE CASCADE`), `achievement_id` (`BIGINT PK FK → public.achievements.id ON DELETE CASCADE`), `unlocked_at` (`TIMESTAMPTZ`).
- **`private.user_streaks`**: `user_id` (`UUID PK FK → auth.users.id ON DELETE CASCADE`), `collection_id` (`BIGINT PK FK → public.collections.id ON DELETE CASCADE`), `current_streak` (`INTEGER DEFAULT 0`), `longest_streak` (`INTEGER DEFAULT 0`), `last_win_date_utc` (`DATE NULL`), `updated_at` (`TIMESTAMPTZ`).
