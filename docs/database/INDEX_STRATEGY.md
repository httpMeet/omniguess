# Index Strategy & Serialization Notes

Indexes are scoped strictly to MVP and leaderboard query patterns — avoiding redundant indexes that slow writes.

## Recommended Indexes

| Table                             | Index Columns / Definition                                                                                                                    | Supports Query Pattern                                       |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| `public.profiles`                 | `UNIQUE (lower(username))`                                                                                                                    | Case-insensitive username lookup & uniqueness.               |
| `public.aliens`                   | `(eligibility_status, display_name)`                                                                                                          | Search/autocomplete of eligible aliens.                      |
| `public.aliens`                   | `(base_alien_id) WHERE base_alien_id IS NOT NULL`                                                                                             | Fetching transformation variants for a base alien.           |
| `public.alien_collections`        | `(collection_id, alien_id)`                                                                                                                   | Listing eligible aliens for a collection.                    |
| `public.alien_colors`             | `(color_id, alien_id)`                                                                                                                        | Reverse color filtering.                                     |
| `public.alien_abilities`          | `(ability_id, alien_id)`                                                                                                                      | Reverse ability filtering.                                   |
| `public.alien_media`              | `(alien_id, media_type, is_spoiler_safe)`                                                                                                     | Safe portrait lookup without leaking spoilers.               |
| `private.guest_sessions`          | `(expires_at)`                                                                                                                                | Periodic cleanup of expired guest identities.                |
| `private.game_rule_versions`      | `UNIQUE (is_active) WHERE is_active = true`                                                                                                   | Enforce at most one active rule version.                     |
| `private.alien_dataset_revisions` | `(alien_id, dataset_version)`                                                                                                                 | Reverse lookup of revisions for an alien.                    |
| `private.daily_challenge_batches` | `(status, created_at DESC)`                                                                                                                   | Batch retry & operational status lookup.                     |
| `private.daily_challenges`        | `UNIQUE (collection_id, challenge_date)`                                                                                                      | One target per collection per UTC day.                       |
| `private.daily_challenges`        | `UNIQUE (id, collection_id, target_alien_id)`                                                                                                 | Backing index for composite FK from `private.game_sessions`. |
| `private.daily_challenges`        | `UNIQUE (id, collection_id, target_alien_id, dataset_version, rule_version)`                                                                  | Full candidate key pinning session versions to challenge.    |
| `private.daily_challenges`        | `(batch_id) WHERE batch_id IS NOT NULL`                                                                                                       | Reverse batch FK lookup & `ON DELETE SET NULL` support.      |
| `private.game_sessions`           | `UNIQUE (user_id, daily_challenge_id) WHERE user_id IS NOT NULL AND mode = 'daily'`                                                           | One daily round per authenticated player per challenge.      |
| `private.game_sessions`           | `UNIQUE (guest_session_id, daily_challenge_id) WHERE guest_session_id IS NOT NULL AND mode = 'daily'`                                         | One daily round per guest identity per challenge.            |
| `private.game_sessions`           | `(user_id, status, started_at DESC) WHERE user_id IS NOT NULL`                                                                                | Resume active session & recent player history.               |
| `private.game_sessions`           | `(guest_session_id, status, started_at DESC) WHERE guest_session_id IS NOT NULL`                                                              | Resume active guest session.                                 |
| `private.game_guesses`            | `UNIQUE (session_id, attempt_number)`                                                                                                         | Ordered round replay & concurrency guard.                    |
| `private.game_guesses`            | `UNIQUE (session_id, guessed_alien_id)`                                                                                                       | Prevent duplicate guesses within a round.                    |
| `private.game_guesses`            | `UNIQUE (session_id, idempotency_key) WHERE idempotency_key IS NOT NULL`                                                                      | Safe idempotent guess retries.                               |
| `private.game_results`            | `(collection_id, challenge_date, final_score DESC, guesses_used ASC, hints_revealed ASC, elapsed_ms ASC) WHERE is_eligible_for_global = true` | Global competitive leaderboard (strict eligibility filter).  |
| `private.game_results`            | `(user_id, completed_at DESC) WHERE user_id IS NOT NULL`                                                                                      | Personal statistics & match history.                         |

## Composite Column Ordering Rationale

- Equality predicates (`collection_id`, `challenge_date`, `is_eligible_for_global`) precede sort keys (`final_score DESC`, `guesses_used ASC`, `hints_revealed ASC`, `elapsed_ms ASC`) so PostgreSQL performs a single ordered index scan.
- Partial indexes omit guest, unlimited, lost, unscored, and anonymized rows from global leaderboard indexes.

## `BIGINT` Safe JavaScript Serialization

PostgreSQL `BIGINT` spans up to `2^63 - 1`, whereas JavaScript's `Number.MAX_SAFE_INTEGER` is `2^53 - 1`:

- **`elapsed_ms` (`BIGINT`)**: Safe as a JS `number` for all practical durations (~285,000 years < `2^53` ms), validated via `Number.isSafeInteger()` before serialization (falling back to `string` if exceeded).
- **High-volume IDs (`game_guesses.id`, `game_hint_usage.id`)**: Always serialize as **`string`** in JSON API payloads.
- **Catalog IDs (`collections`, `aliens`, `species`, `planets`, `colors`, `abilities`)**: Well within JS safe integers.
