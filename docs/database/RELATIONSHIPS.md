# Relationships & Deletion Behavior

Every foreign key relationship, cardinality, and `ON DELETE` policy in the OmniGuess schema.

| Child Table.Column                                                           | Parent Table.Column                                             | Cardinality | On Delete  | Rationale                                                                          |
| ---------------------------------------------------------------------------- | --------------------------------------------------------------- | ----------- | ---------- | ---------------------------------------------------------------------------------- |
| `public.profiles.id`                                                         | `auth.users.id`                                                 | 1:0..1      | `CASCADE`  | Profile has no meaning without the auth account.                                   |
| `public.user_preferences.user_id`                                            | `public.profiles.id`                                            | 1:0..1      | `CASCADE`  | Personal settings removed with account.                                            |
| `private.guest_sessions.converted_user_id`                                   | `auth.users.id`                                                 | N:0..1      | `SET NULL` | Preserve conversion record if account is later deleted.                            |
| `public.aliens.species_id`                                                   | `public.species.id`                                             | N:0..1      | `RESTRICT` | Protect shared species taxonomy (optional for unknown species).                    |
| `public.aliens.home_planet_id`                                               | `public.planets.id`                                             | N:0..1      | `RESTRICT` | Protect shared planet taxonomy (optional for unknown homeworld).                   |
| `public.aliens.first_appearance_collection_id`                               | `public.collections.id`                                         | N:0..1      | `RESTRICT` | Preserve era provenance.                                                           |
| `public.aliens.base_alien_id`                                                | `public.aliens.id`                                              | N:0..1      | `RESTRICT` | Prevent orphaned transformation variants (`READ COMMITTED` trigger blocks cycles). |
| `public.alien_collections.alien_id`                                          | `public.aliens.id`                                              | N:M         | `CASCADE`  | Junction row removed with alien.                                                   |
| `public.alien_collections.collection_id`                                     | `public.collections.id`                                         | N:M         | `CASCADE`  | Primary collections only (`is_combined = false`, `READ COMMITTED` trigger).        |
| `public.alien_colors.alien_id`                                               | `public.aliens.id`                                              | N:M         | `CASCADE`  | Junction row removed with alien.                                                   |
| `public.alien_colors.color_id`                                               | `public.colors.id`                                              | N:M         | `RESTRICT` | Protect shared color taxonomy.                                                     |
| `public.alien_abilities.alien_id`                                            | `public.aliens.id`                                              | N:M         | `CASCADE`  | Junction row removed with alien.                                                   |
| `public.alien_abilities.ability_id`                                          | `public.abilities.id`                                           | N:M         | `RESTRICT` | Protect shared ability taxonomy.                                                   |
| `public.alien_media.alien_id`                                                | `public.aliens.id`                                              | N:1         | `CASCADE`  | Media metadata belongs to alien (Storage cleanup runs separately).                 |
| `public.alien_media.collection_id`                                           | `public.collections.id`                                         | N:0..1      | `RESTRICT` | Prevents deleting a collection from publishing hidden media.                       |
| `private.alien_hints.alien_id`                                               | `public.aliens.id`                                              | N:1         | `CASCADE`  | Hints belong exclusively to the alien.                                             |
| `private.daily_challenges.collection_id`                                     | `public.collections.id`                                         | N:1         | `RESTRICT` | Historical challenges remain auditable.                                            |
| `private.daily_challenges.target_alien_id`                                   | `public.aliens.id`                                              | N:1         | `RESTRICT` | Never break historical daily challenge targets.                                    |
| `private.daily_challenges.batch_id`                                          | `private.daily_challenge_batches.id`                            | N:0..1      | `SET NULL` | Challenge survives batch log pruning.                                              |
| `private.game_sessions.user_id`                                              | `auth.users.id`                                                 | N:0..1      | `SET NULL` | Anonymized via `BEFORE DELETE` trigger (sets `is_anonymized`).                     |
| `private.game_sessions.guest_session_id`                                     | `private.guest_sessions.id`                                     | N:0..1      | `SET NULL` | Anonymized via `BEFORE DELETE` trigger (sets `is_anonymized`).                     |
| `private.game_sessions.collection_id`                                        | `public.collections.id`                                         | N:1         | `RESTRICT` | Preserve historical round context.                                                 |
| `private.game_sessions.(daily_challenge_id, collection_id, target_alien_id)` | `private.daily_challenges.(id, collection_id, target_alien_id)` | N:0..1      | `RESTRICT` | **Composite FK**: enforces exact daily collection & target match.                  |
| `private.game_sessions.target_alien_id`                                      | `public.aliens.id`                                              | N:1         | `RESTRICT` | Preserve round answer integrity (applies to unlimited too).                        |
| `private.game_sessions.rule_version`                                         | `private.game_rule_versions.version`                            | N:1         | `RESTRICT` | Preserve exact rules used during the round.                                        |
| `private.game_guesses.session_id`                                            | `private.game_sessions.id`                                      | N:1         | `CASCADE`  | Guesses exist solely within a session.                                             |
| `private.game_guesses.guessed_alien_id`                                      | `public.aliens.id`                                              | N:1         | `RESTRICT` | Preserve guess history accuracy.                                                   |
| `private.game_hint_usage.session_id`                                         | `private.game_sessions.id`                                      | N:1         | `CASCADE`  | Hint reveals exist solely within a session.                                        |
| `private.game_hint_usage.hint_id`                                            | `private.alien_hints.id`                                        | N:1         | `RESTRICT` | Preserve hint usage auditability.                                                  |
| `private.game_results.session_id`                                            | `private.game_sessions.id`                                      | 1:1         | `CASCADE`  | Unique FK (`session_id`), NOT a second PK.                                         |
| `private.game_results.user_id`                                               | `auth.users.id`                                                 | N:0..1      | `SET NULL` | Anonymized via `BEFORE DELETE` trigger (clears global eligibility).                |
| `private.game_results.collection_id`                                         | `public.collections.id`                                         | N:1         | `RESTRICT` | Preserve leaderboard context.                                                      |
| `private.game_results.rule_version`                                          | `private.game_rule_versions.version`                            | N:1         | `RESTRICT` | Preserve scoring rule version.                                                     |
| `public.user_achievements.user_id` _(Ph 13)_                                 | `public.profiles.id`                                            | N:M         | `CASCADE`  | Personal badges removed with account.                                              |
| `public.user_achievements.achievement_id` _(Ph 13)_                          | `public.achievements.id`                                        | N:M         | `CASCADE`  | Unlocks removed if achievement retired.                                            |
| `private.user_streaks.user_id` _(Ph 13)_                                     | `auth.users.id`                                                 | N:M         | `CASCADE`  | Personal streak summary removed with account.                                      |
| `private.user_streaks.collection_id` _(Ph 13)_                               | `public.collections.id`                                         | N:M         | `CASCADE`  | Collection streak summary removed with collection.                                 |

## Resolving `ON DELETE SET NULL` vs Ownership CHECK Constraint

A bare `ON DELETE SET NULL` would leave `user_id = NULL, guest_session_id = NULL, is_anonymized = false`, violating the 3-state ownership `CHECK` constraint — including if an admin deletes a user directly from the Supabase Dashboard.

**Solution**: Install `BEFORE DELETE` triggers on both `auth.users` and `private.guest_sessions`:

- **`auth.users` delete trigger**: atomically updates `private.game_sessions` (`is_anonymized = true, user_id = NULL`) and `private.game_results` (`is_anonymized = true, is_eligible_for_global = false, user_id = NULL`) — and expires any still-`active` sessions (`status = 'expired', completed_at = now()`) — **before** the FK delete completes.
- **`private.guest_sessions` delete trigger**: atomically updates `private.game_sessions` (`is_anonymized = true, guest_session_id = NULL`) and expires any still-`active` guest rounds before removing the expired guest row.

## Guest-to-Account Conversion (Phase 11)

When a guest signs in with Google:

- Record `private.guest_sessions.converted_user_id = auth.uid()`.
- Transfer non-competitive personal history only if desired; **keep `is_guest_origin = true` permanently** on every round started as a guest so it can **never** become globally leaderboard-eligible (`is_eligible_for_global = false`).
