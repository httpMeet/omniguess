# Phase 4D.1 — Database Security, Effective Permissions & RLS Audit

Evidence-driven security audit executed against the local OmniGuess Supabase Docker stack (`supabase_db_omniguess`, PostgreSQL 17.12, `127.0.0.1:54322`, local PostgREST `127.0.0.1:54321`).

## Executive Summary

- **21/21 application tables** (`11 public`, `10 private`) now have Row Level Security enabled.
- **23/23 application-owned functions** enforce `SET search_path = ''` and have **zero** `PUBLIC`, `anon`, or `authenticated` `EXECUTE` privileges.
- **`omniguess_definer`** is verified `NOLOGIN`, `NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`, `NOREPLICATION`, `NOBYPASSRLS`, with only `USAGE` on `private` and minimal column-level grants.
- **2 targeted findings remediated** in forward-only migration `20270101112118_harden_security_audit_gaps.sql`.

## Findings & Remediations

| ID   | Severity   | Affected Object                            | Finding                                                                                    | Remediation                                                                                                     | Evidence                 |
| ---- | ---------- | ------------------------------------------ | ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------- | ------------------------ |
| S-01 | Low/Medium | `private.guest_sessions`                   | Only table out of 21 without RLS enabled (`rowsecurity = false`)                           | Enabled deny-by-default RLS (zero client policies, no `FORCE ROW LEVEL SECURITY`)                               | `phase_4d1_security.sql` |
| S-02 | Medium     | `private.validate_game_result_integrity()` | Allowed direct out-of-sync result anonymization/user clearing while session remained owned | Added `UPDATE` check locking `private.game_sessions FOR SHARE` to verify matching `user_id` and `is_anonymized` | `phase_4d1_security.sql` |

## Effective Role × Table Access Matrix (All 21 Tables)

| Schema    | Table                                       | RLS | `anon`                                                              | `authenticated`                                      | `omniguess_definer`               |
| --------- | ------------------------------------------- | --- | ------------------------------------------------------------------- | ---------------------------------------------------- | --------------------------------- |
| `public`  | `profiles`                                  | ON  | Denied                                                              | `SELECT` / `UPDATE (username, avatar_url)` (own row) | Denied                            |
| `public`  | `collections`                               | ON  | `SELECT` (`is_available = true`)                                    | `SELECT` (`is_available = true`)                     | Denied                            |
| `public`  | `species`, `planets`, `colors`, `abilities` | ON  | `SELECT`                                                            | `SELECT`                                             | Denied                            |
| `public`  | `aliens`                                    | ON  | `SELECT` (eligible, excl. `metadata`)                               | `SELECT` (eligible, excl. `metadata`)                | Denied                            |
| `public`  | `alien_collections`                         | ON  | `SELECT` (eligible + available)                                     | `SELECT` (eligible + available)                      | Denied                            |
| `public`  | `alien_colors`, `alien_abilities`           | ON  | `SELECT` (eligible alien)                                           | `SELECT` (eligible alien)                            | Denied                            |
| `public`  | `alien_media`                               | ON  | `SELECT` (safe portrait, `public-aliens`, eligible, available coll) | Same                                                 | Denied                            |
| `private` | `guest_sessions`                            | ON  | Denied (`private` not exposed)                                      | Denied                                               | Denied                            |
| `private` | `game_rule_versions`                        | ON  | Denied                                                              | Denied                                               | `SELECT (version, max_guesses)`   |
| `private` | `alien_hints`                               | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `alien_dataset_revisions`                   | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `daily_challenge_batches`                   | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `daily_challenges`                          | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `game_sessions`                             | ON  | Denied                                                              | Denied                                               | `SELECT` / `UPDATE` (narrow cols) |
| `private` | `game_guesses`                              | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `game_hint_usage`                           | ON  | Denied                                                              | Denied                                               | Denied                            |
| `private` | `game_results`                              | ON  | Denied                                                              | Denied                                               | `SELECT` / `UPDATE` (narrow cols) |

## `omniguess_definer` Function & Permission Inventory

- Owns **only**: `private.trg_anonymize_deleted_user()` and `private.trg_anonymize_deleted_guest()`.
- Role members: `postgres` only (neither `anon` nor `authenticated`).
- Schema privileges: `USAGE` on `private` (temporary `CREATE` revoked after ownership transfers).
- Verified **no access** to `private.guest_sessions`, `private.daily_challenges`, `private.alien_hints`, `private.alien_dataset_revisions`, or `public.aliens.metadata`.

## Local PostgREST HTTP Verification (`http://127.0.0.1:54321`)

| Check                                                       | Expected | Actual     |
| ----------------------------------------------------------- | -------- | ---------- |
| `GET /rest/v1/collections?select=id,slug,...`               | 200      | `HTTP 200` |
| `GET /rest/v1/aliens?select=id,slug,display_name`           | 200      | `HTTP 200` |
| `GET /rest/v1/aliens?select=metadata`                       | 401/403  | `HTTP 401` |
| `GET /rest/v1/profiles?select=id,username`                  | 401/403  | `HTTP 401` |
| `GET /rest/v1/daily_challenges` (`Accept-Profile: private`) | 406/404  | `HTTP 406` |
| `POST /rest/v1/species` (anon)                              | 401/403  | `HTTP 401` |

## Outstanding Phase 4D.2 Responsibilities

- Narrowly scoped `SECURITY DEFINER` gameplay RPCs (start session, submit guess, reveal hint, abandon session, leaderboard view) and guest cookie verification flow.
- Trusted guest conversion RPC acquiring `private.guest_sessions FOR UPDATE` **before** updating `private.game_sessions`.
- Raw guess history 90-day retention cleanup job and daily challenge batch generator.
