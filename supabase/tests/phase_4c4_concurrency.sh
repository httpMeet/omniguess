#!/usr/bin/env bash
set -euo pipefail

# Phase 4C.4 — Real Concurrency Verification using a Disposable Local Database
#
# Creates an isolated temporary database inside `supabase_db_omniguess`, replays all
# migrations, executes real parallel PostgreSQL connections testing:
#   1. Competing active rule-version activation.
#   2. Concurrent creation of the same daily challenge.
#   3. Competing attempts to publish differing answers on the same draft challenge.
# Drops the disposable database and removes temp dir unconditionally on exit.
# Never modifies or disables triggers in the primary local `postgres` database.

CONTAINER="supabase_db_omniguess"
RUN_ID="$(date +%s)_$$_${RANDOM}"
TEST_DB="omniguess_t4c4_${RUN_ID}"
TMP_DIR="$(mktemp -d)"
BG_PIDS=()

ADMIN_PSQL=(docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -At)
TEST_PSQL=(docker exec -i "$CONTAINER" psql -U postgres -d "$TEST_DB" -v ON_ERROR_STOP=1 -q -At)

wait_for_active() {
  local marker="$1"
  local attempts=0
  local found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${TEST_PSQL[@]}" <<SQL
SELECT count(*)
FROM pg_stat_activity
WHERE datname = current_database()
  AND state IN ('active', 'idle in transaction')
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    if [[ "$found" -ge 1 ]]; then return 0; fi
    sleep 0.05
    attempts=$((attempts + 1))
  done
  echo "FAIL: Active query '${marker}' not observed" >&2
  return 1
}

wait_for_lock() {
  local marker="$1"
  local attempts=0
  local found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${TEST_PSQL[@]}" <<SQL
SELECT count(*)
FROM pg_stat_activity
WHERE datname = current_database()
  AND wait_event_type = 'Lock'
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    if [[ "$found" -ge 1 ]]; then return 0; fi
    sleep 0.05
    attempts=$((attempts + 1))
  done
  echo "FAIL: Lock waiter '${marker}' not observed" >&2
  return 1
}

cleanup() {
  local exit_code=$?
  local cleanup_rc=0
  set +e

  for pid in "${BG_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  sleep 0.1
  for pid in "${BG_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
    [[ -n "$pid" ]] && wait "$pid" 2>/dev/null || true
  done

  if ! "${ADMIN_PSQL[@]}" >/dev/null 2>&1 <<SQL
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${TEST_DB}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${TEST_DB};
SQL
  then
    echo "ERROR: Failed to drop disposable database ${TEST_DB}" >&2
    cleanup_rc=1
  fi

  if [[ -d "$TMP_DIR" ]] && ! rm -rf "$TMP_DIR"; then
    echo "ERROR: Failed to remove temp dir ${TMP_DIR}" >&2
    cleanup_rc=1
  fi

  if [[ "$exit_code" -ne 0 ]]; then exit "$exit_code"; fi
  exit "$cleanup_rc"
}
trap cleanup EXIT

echo "==> Creating disposable test database: ${TEST_DB}"
"${ADMIN_PSQL[@]}" -c "CREATE DATABASE ${TEST_DB};"

# Minimal auth stub for replaying migrations in isolated DB
"${TEST_PSQL[@]}" >/dev/null <<'SQL'
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (id uuid PRIMARY KEY);
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid; $$;
SQL

for mig in supabase/migrations/*.sql; do
  "${TEST_PSQL[@]}" <"$mig" >/dev/null
done
echo "    Applied all $(ls -1 supabase/migrations/*.sql | wc -l) migrations cleanly"

# Seed minimal synthetic fixtures in disposable DB
FIXTURES="$("${TEST_PSQL[@]}" <<'SQL'
WITH c AS (SELECT id FROM public.collections WHERE slug = 'classic'),
     r AS (SELECT version FROM private.game_rule_versions WHERE is_active = true),
     a1 AS (
       INSERT INTO public.aliens (slug, display_name, eligibility_status)
       VALUES ('conc-a1', 'Conc A1', 'eligible') RETURNING id
     ),
     a2 AS (
       INSERT INTO public.aliens (slug, display_name, eligibility_status)
       VALUES ('conc-a2', 'Conc A2', 'eligible') RETURNING id
     ),
     v2 AS (
       INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
       SELECT max_guesses, '{"small":3,"detailed":5,"silhouette":null,"first_letter":null}'::jsonb, scoring_config, false
       FROM private.game_rule_versions WHERE is_active = true
       RETURNING version
     ),
     v3 AS (
       INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
       SELECT max_guesses, '{"small":2,"detailed":4,"silhouette":6,"first_letter":8}'::jsonb, scoring_config, false
       FROM private.game_rule_versions WHERE is_active = true
       RETURNING version
     ),
     m1 AS (
       INSERT INTO public.alien_collections (alien_id, collection_id)
       SELECT a1.id, c.id FROM a1, c
     ),
     m2 AS (
       INSERT INTO public.alien_collections (alien_id, collection_id)
       SELECT a2.id, c.id FROM a2, c
     ),
     a3 AS (
       INSERT INTO public.aliens (slug, display_name, eligibility_status)
       VALUES ('conc-a3', 'Conc A3', 'eligible') RETURNING id
     ),
     m3 AS (
       INSERT INTO public.alien_collections (alien_id, collection_id)
       SELECT a3.id, c.id FROM a3, c
     )
SELECT c.id, r.version, v2.version, v3.version, a1.id, a2.id, a3.id
FROM c, r, v2, v3, a1, a2, a3;
SQL
)"
IFS='|' read -r COLL_ID V1 V2 V3 A1 A2 A3 <<<"$FIXTURES"

# Publish snapshots in a separate statement after live memberships commit.
"${TEST_PSQL[@]}" >/dev/null <<SQL
INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES
  (1, ${A1}, '{"slug":"conc-a1","display_name":"Conc A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb),
  (1, ${A2}, '{"slug":"conc-a2","display_name":"Conc A2","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
SQL

# ---------------------------------------------------------------------------
# Test 1: Competing active rule-version activation (v2 vs v3)
# ---------------------------------------------------------------------------
echo "==> Test 1: Competing active rule-version activation (v${V2} vs v${V3})"
"${TEST_PSQL[@]}" -c "UPDATE private.game_rule_versions SET is_active = false WHERE version = ${V1};"

F1="${TMP_DIR}/t1.fifo"; mkfifo "$F1"
O1="${TMP_DIR}/t1a.out"; O2="${TMP_DIR}/t1b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_RULE_ACT */ UPDATE private.game_rule_versions SET is_active = true WHERE version = ${V2};
SQL
    cat "$F1"
    echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_RULE_ACT"

(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_RULE_ACT */ UPDATE private.game_rule_versions SET is_active = true WHERE version = ${V3};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_RULE_ACT"
echo "SELECT 1;" >"$F1"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
ACTIVE_CNT="$("${TEST_PSQL[@]}" -c "SELECT count(*) FROM private.game_rule_versions WHERE is_active = true;")"
if [[ "$R1" -eq 0 && "$R2" -ne 0 && "$ACTIVE_CNT" -eq 1 ]] && grep -q "game_rule_versions_single_active_uidx" "$O2"; then
  echo "PASS: Test 1 (lock wait verified; exactly 1 active rule version, loser rejected with 23505)"
else
  echo "FAIL: Test 1 R1=$R1 R2=$R2 active=$ACTIVE_CNT"; cat "$O1"; cat "$O2"; exit 1
fi

# ---------------------------------------------------------------------------
# Test 2: Concurrent creation of the same daily challenge
# ---------------------------------------------------------------------------
echo "==> Test 2: Concurrent creation of same daily challenge"
F2="${TMP_DIR}/t2.fifo"; mkfifo "$F2"
O1="${TMP_DIR}/t2a.out"; O2="${TMP_DIR}/t2b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_DC_INS */ INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
VALUES (${COLL_ID}, '2099-05-01', ${A1}, 1, ${V2}, true);
SQL
    cat "$F2"
    echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_DC_INS"

(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_DC_INS */ INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
VALUES (${COLL_ID}, '2099-05-01', ${A2}, 1, ${V2}, true);
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_DC_INS"
echo "SELECT 1;" >"$F2"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "daily_challenges_collection_date_unique" "$O2"; then
  echo "PASS: Test 2 (lock wait verified; duplicate daily challenge rejected with 23505)"
else
  echo "FAIL: Test 2 R1=$R1 R2=$R2"; cat "$O1"; cat "$O2"; exit 1
fi

# ---------------------------------------------------------------------------
# Test 3: Competing attempts to publish differing answers on same draft
# ---------------------------------------------------------------------------
echo "==> Test 3: Competing publish of differing answers on same draft"
DRAFT_ID="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
VALUES (${COLL_ID}, '2099-05-02', ${A1}, 1, ${V2}, false)
RETURNING id;
SQL
)"

F3="${TMP_DIR}/t3.fifo"; mkfifo "$F3"
O1="${TMP_DIR}/t3a.out"; O2="${TMP_DIR}/t3b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_DC_PUB */ UPDATE private.daily_challenges SET target_alien_id = ${A1}, is_published = true WHERE id = ${DRAFT_ID};
SQL
    cat "$F3"
    echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_DC_PUB"

(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_DC_PUB */ UPDATE private.daily_challenges SET target_alien_id = ${A2}, is_published = true WHERE id = ${DRAFT_ID};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_DC_PUB"
echo "SELECT 1;" >"$F3"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
FINAL_TARGET="$("${TEST_PSQL[@]}" -c "SELECT target_alien_id FROM private.daily_challenges WHERE id = ${DRAFT_ID};")"
if [[ "$R1" -eq 0 && "$R2" -ne 0 && "$FINAL_TARGET" -eq "$A1" ]] && grep -q "is immutable" "$O2"; then
  echo "PASS: Test 3 (lock wait verified; winning publish kept A1, competing publish rejected)"
else
  echo "FAIL: Test 3 R1=$R1 R2=$R2 target=$FINAL_TARGET"; cat "$O1"; cat "$O2"; exit 1
fi

# ---------------------------------------------------------------------------
# Test 4: Concurrent membership DELETE vs dataset revision publication
# ---------------------------------------------------------------------------
echo "==> Test 4: Concurrent membership DELETE vs dataset revision publication"
F4="${TMP_DIR}/t4.fifo"; mkfifo "$F4"
O1="${TMP_DIR}/t4a.out"; O2="${TMP_DIR}/t4b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_MEM_DEL */ DELETE FROM public.alien_collections WHERE alien_id = ${A3} AND collection_id = ${COLL_ID};
SQL
    cat "$F4"
    echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_MEM_DEL"

(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_SNAP_PUB */ INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES (1, ${A3}, '{"slug":"conc-a3","display_name":"Conc A3","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_SNAP_PUB"
echo "SELECT 1;" >"$F4"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "do not match alien" "$O2"; then
  echo "PASS: Test 4 (lock wait verified; stale snapshot publication rejected after concurrent DELETE)"
else
  echo "FAIL: Test 4 R1=$R1 R2=$R2"; cat "$O1"; cat "$O2"; exit 1
fi

echo "==> All Phase 4C.4 concurrency tests passed; dropping disposable DB on exit"
