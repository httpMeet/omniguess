#!/usr/bin/env bash
set -euo pipefail

# Phase 4C.5.1 — Comprehensive Real Concurrency Verification (Disposable Local DB)
#
# Replays ALL migrations in an isolated temporary database inside supabase_db_omniguess.
# Tests real parallel PostgreSQL connections with mandatory pg_stat_activity lock waits.

CONTAINER="supabase_db_omniguess"
RUN_ID="$(date +%s)_$$_${RANDOM}"
TEST_DB="omniguess_t4c51_${RUN_ID}"
TMP_DIR="$(mktemp -d)"
BG_PIDS=()

ADMIN_PSQL=(docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -At)
TEST_PSQL=(docker exec -i "$CONTAINER" psql -U postgres -d "$TEST_DB" -v ON_ERROR_STOP=1 -q -At)

wait_for_active() {
  local marker="$1" attempts=0 found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${TEST_PSQL[@]}" <<SQL
SELECT count(*) FROM pg_stat_activity
WHERE datname = current_database()
  AND state IN ('active', 'idle in transaction')
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    [[ "$found" -ge 1 ]] && return 0
    sleep 0.05; attempts=$((attempts + 1))
  done
  echo "FAIL: Active query '${marker}' not observed" >&2; return 1
}

wait_for_lock() {
  local marker="$1" attempts=0 found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${TEST_PSQL[@]}" <<SQL
SELECT count(*) FROM pg_stat_activity
WHERE datname = current_database()
  AND wait_event_type = 'Lock'
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    [[ "$found" -ge 1 ]] && return 0
    sleep 0.05; attempts=$((attempts + 1))
  done
  echo "FAIL: Lock waiter '${marker}' not observed" >&2; return 1
}

cleanup() {
  local exit_code=$? cleanup_rc=0
  set +e
  for pid in "${BG_PIDS[@]:-}"; do
    [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && kill -TERM "$pid" 2>/dev/null || true
  done
  sleep 0.1
  for pid in "${BG_PIDS[@]:-}"; do
    [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && kill -KILL "$pid" 2>/dev/null || true
    [[ -n "$pid" ]] && wait "$pid" 2>/dev/null || true
  done
  "${ADMIN_PSQL[@]}" >/dev/null 2>&1 <<SQL || cleanup_rc=1
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${TEST_DB}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${TEST_DB};
SQL
  [[ -d "$TMP_DIR" ]] && rm -rf "$TMP_DIR" || cleanup_rc=1
  [[ "$exit_code" -ne 0 ]] && exit "$exit_code"
  exit "$cleanup_rc"
}
trap cleanup EXIT

run_race() {
  local label="$1" sql_a="$2" sql_b="$3" expect_err="$4"
  local f="${TMP_DIR}/${label}.fifo" oa="${TMP_DIR}/${label}_a.out" ob="${TMP_DIR}/${label}_b.out"
  mkfifo "$f"
  (
    {
      cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_${label} */ ${sql_a}
SQL
      cat "$f"
      echo "COMMIT;"
    } | "${TEST_PSQL[@]}" >"$oa" 2>&1
  ) &
  local pa=$!; BG_PIDS+=("$pa")
  wait_for_active "HOLD_${label}"

  (
    "${TEST_PSQL[@]}" >"$ob" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_${label} */ ${sql_b}
COMMIT;
SQL
  ) &
  local pb=$!; BG_PIDS+=("$pb")
  wait_for_lock "WAIT_${label}"
  echo "SELECT 1;" >"$f"

  set +e; wait "$pa"; local ra=$?; wait "$pb"; local rb=$?; set -e
  if [[ "$ra" -eq 0 && "$rb" -ne 0 ]] && grep -q "$expect_err" "$ob"; then
    echo "PASS: ${label}"
  else
    echo "FAIL: ${label} ra=$ra rb=$rb"; cat "$oa"; cat "$ob"; exit 1
  fi
}

echo "==> Creating disposable test database: ${TEST_DB}"
"${ADMIN_PSQL[@]}" -c "CREATE DATABASE ${TEST_DB};"

"${TEST_PSQL[@]}" >/dev/null <<'SQL'
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (id uuid PRIMARY KEY, email text);
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid; $$;
SQL

for mig in supabase/migrations/*.sql; do
  "${TEST_PSQL[@]}" <"$mig" >/dev/null
done
echo "    Applied all $(ls -1 supabase/migrations/*.sql | wc -l) migrations cleanly"

U1="00000000-0000-0000-0000-00000004c511"
U2="00000000-0000-0000-0000-00000004c512"
IDEM="00000000-0000-0000-0000-00000004c5aa"
T0="2098-06-01 10:00:00+00"
T1="2098-06-01 10:05:00+00"

FIX="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO auth.users (id, email) VALUES ('${U1}', 'c1@example.invalid'), ('${U2}', 'c2@example.invalid');
WITH c AS (SELECT id FROM public.collections WHERE slug = 'classic'),
     r AS (SELECT version FROM private.game_rule_versions WHERE is_active = true),
     g1 AS (INSERT INTO private.guest_sessions (token_hash) VALUES (repeat('c', 64)) RETURNING id),
     g2 AS (INSERT INTO private.guest_sessions (token_hash) VALUES (repeat('d', 64)) RETURNING id),
     a1 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a1', 'A1', 'eligible') RETURNING id),
     a2 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a2', 'A2', 'eligible') RETURNING id),
     a3 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a3', 'A3', 'eligible') RETURNING id),
     a4 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a4', 'A4', 'eligible') RETURNING id),
     a5 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a5', 'A5', 'eligible') RETURNING id),
     a6 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a6', 'A6', 'eligible') RETURNING id),
     a7 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('c51-a7', 'A7', 'eligible') RETURNING id),
     m1 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a1.id, c.id FROM a1, c),
     m2 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a2.id, c.id FROM a2, c),
     m3 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a3.id, c.id FROM a3, c),
     m4 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a4.id, c.id FROM a4, c),
     m7 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a7.id, c.id FROM a7, c)
SELECT c.id, r.version, g1.id, g2.id, a1.id, a2.id, a3.id, a4.id, a5.id, a6.id, a7.id
FROM c, r, g1, g2, a1, a2, a3, a4, a5, a6, a7;
SQL
)"
IFS='|' read -r COLL V1 G1 G2 A1 A2 A3 A4 A5 A6 A7 <<<"$FIX"

"${TEST_PSQL[@]}" >/dev/null <<SQL
INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES
  (1, ${A1}, '{"slug":"c51-a1","display_name":"A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{"small":"s1","first_letter":"A"}'::jsonb),
  (1, ${A2}, '{"slug":"c51-a2","display_name":"A2","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb),
  (1, ${A3}, '{"slug":"c51-a3","display_name":"A3","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb),
  (1, ${A4}, '{"slug":"c51-a4","display_name":"A4","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
SQL

DC="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
VALUES (${COLL}, '2098-06-01', ${A1}, 1, ${V1}, true) RETURNING id;
SQL
)"

# 1. Registered daily session race
run_race "reg_daily" \
  "INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at) VALUES ('${U1}', false, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1, '${T0}', '${T0}');" \
  "INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at) VALUES ('${U1}', false, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1, '${T0}', '${T0}');" \
  "game_sessions_user_daily_uidx"

# 2. Guest daily session race
run_race "guest_daily" \
  "INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at) VALUES ('${G1}', true, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1, '${T0}', '${T0}');" \
  "INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at) VALUES ('${G1}', true, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1, '${T0}', '${T0}');" \
  "game_sessions_guest_daily_uidx"

SID="$("${TEST_PSQL[@]}" -c "SELECT id FROM private.game_sessions WHERE user_id = '${U1}' LIMIT 1;")"

# 3. Duplicate guessed alien race
run_race "dup_guess" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot) VALUES ('${SID}', ${A2}, 1, false, '{}'::jsonb, '{}'::jsonb);" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot) VALUES ('${SID}', ${A2}, 2, false, '{}'::jsonb, '{}'::jsonb);" \
  "game_guesses_session_alien_unique"

# 4. Duplicate attempt number race (DIFFERENT aliens, SAME attempt number!)
run_race "dup_attempt" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot) VALUES ('${SID}', ${A3}, 2, false, '{}'::jsonb, '{}'::jsonb);" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot) VALUES ('${SID}', ${A4}, 2, false, '{}'::jsonb, '{}'::jsonb);" \
  "game_guesses_session_attempt_unique"

# 5. Duplicate idempotency key race (DIFFERENT aliens & attempt numbers, SAME idempotency_key!)
SID_IDEM="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
VALUES ('${U1}', false, ${COLL}, 'unlimited', ${A1}, ${V1}, 1, '${T0}', '${T0}') RETURNING id;
SQL
)"
run_race "dup_idem" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot, idempotency_key) VALUES ('${SID_IDEM}', ${A2}, 1, false, '{}'::jsonb, '{}'::jsonb, '${IDEM}');" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot, idempotency_key) VALUES ('${SID_IDEM}', ${A3}, 2, false, '{}'::jsonb, '{}'::jsonb, '${IDEM}');" \
  "game_guesses_session_idempotency_uidx"

# 6. Duplicate hint reveal race
run_race "dup_hint" \
  "INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES ('${SID}', 'small');" \
  "INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES ('${SID}', 'small');" \
  "game_hint_usage_session_type_unique"

# 7. Guess insertion vs terminal session transition
run_race "guess_vs_term" \
  "UPDATE private.game_sessions SET status='won', guess_count=2, last_activity_at='${T1}', completed_at='${T1}', elapsed_ms=300000 WHERE id='${SID}';" \
  "INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot) VALUES ('${SID}', ${A4}, 3, false, '{}'::jsonb, '{}'::jsonb);" \
  "non-active or anonymized"

# 8. Hint insertion vs terminal session transition
run_race "hint_vs_term" \
  "UPDATE private.game_sessions SET status='won', guess_count=1, last_activity_at='${T1}', completed_at='${T1}', elapsed_ms=300000 WHERE id='${SID_IDEM}';" \
  "INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES ('${SID_IDEM}', 'small');" \
  "non-active or anonymized"

# 9. Duplicate result race
run_race "dup_result" \
  "INSERT INTO private.game_results (session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global, collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed, elapsed_ms, final_score, rule_version, completed_at) VALUES ('${SID}', '${U1}', false, false, true, ${COLL}, 'daily', '2098-06-01', true, 2, 1, 300000, 880, ${V1}, '${T1}');" \
  "INSERT INTO private.game_results (session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global, collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed, elapsed_ms, final_score, rule_version, completed_at) VALUES ('${SID}', '${U1}', false, false, true, ${COLL}, 'daily', '2098-06-01', true, 2, 1, 300000, 880, ${V1}, '${T1}');" \
  "game_results_session_id_unique"

# 10. Membership INSERT starts first vs snapshot publication (claiming [])
run_race "mem_ins_vs_pub" \
  "INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${A5}, ${COLL});" \
  "INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot) VALUES (1, ${A5}, '{\"slug\":\"c51-a5\",\"display_name\":\"A5\",\"species\":null,\"home_planet\":null,\"colors\":[],\"height_status\":\"unknown\",\"height_cm\":null,\"height_max_cm\":null,\"arm_count\":null,\"can_fly\":null,\"abilities\":[],\"transformation_type\":\"standard\",\"collections\":[]}'::jsonb, '{}'::jsonb);" \
  "do not match alien"

# 11. Snapshot publication starts FIRST vs membership INSERT (TX2 blocks on parent alien FOR UPDATE)
F_P1="${TMP_DIR}/p1.fifo"; mkfifo "$F_P1"
O1="${TMP_DIR}/p1a.out"; O2="${TMP_DIR}/p1b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_PUB_INS */ INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES (1, ${A6}, '{"slug":"c51-a6","display_name":"A6","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":[]}'::jsonb, '{}'::jsonb);
SQL
    cat "$F_P1"; echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_PUB_INS"
(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_INS_AFTER_PUB */ INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${A6}, ${COLL});
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_INS_AFTER_PUB"
echo "SELECT 1;" >"$F_P1"
set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -eq 0 ]]; then
  echo "PASS: pub_before_mem_ins (lock wait verified; snapshot persisted [] and subsequent INSERT committed cleanly)"
else
  echo "FAIL: pub_before_mem_ins R1=$R1 R2=$R2"; cat "$O1"; cat "$O2"; exit 1
fi

# 12. Snapshot publication starts FIRST vs membership DELETE (TX2 blocks on parent alien FOR UPDATE)
F_P2="${TMP_DIR}/p2.fifo"; mkfifo "$F_P2"
O1="${TMP_DIR}/p2a.out"; O2="${TMP_DIR}/p2b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_PUB_DEL */ INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES (1, ${A7}, '{"slug":"c51-a7","display_name":"A7","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
SQL
    cat "$F_P2"; echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$O1" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active "HOLD_PUB_DEL"
(
  "${TEST_PSQL[@]}" >"$O2" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_DEL_AFTER_PUB */ DELETE FROM public.alien_collections WHERE alien_id = ${A7} AND collection_id = ${COLL};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")
wait_for_lock "WAIT_DEL_AFTER_PUB"
echo "SELECT 1;" >"$F_P2"
set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -eq 0 ]]; then
  echo "PASS: pub_before_mem_del (lock wait verified; snapshot persisted [classic] before DELETE committed)"
else
  echo "FAIL: pub_before_mem_del R1=$R1 R2=$R2"; cat "$O1"; cat "$O2"; exit 1
fi

# 13. Guest deletion vs guest-to-account conversion race
GS_CONV="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
VALUES ('${G2}', true, ${COLL}, 'unlimited', ${A1}, ${V1}, 1, '${T0}', '${T0}') RETURNING id;
SQL
)"
"${TEST_PSQL[@]}" >/dev/null -c "UPDATE private.guest_sessions SET converted_user_id = '${U2}' WHERE id = '${G2}';"
run_race "guest_del_vs_conv" \
  "DELETE FROM private.guest_sessions WHERE id = '${G2}';" \
  "UPDATE private.game_sessions SET user_id = '${U2}', guest_session_id = NULL WHERE id = '${GS_CONV}';" \
  "Anonymization on game session"

# 14. Account deletion vs session update race (uses its own active registered session)
GS_ACCT="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
VALUES ('${U2}', false, ${COLL}, 'unlimited', ${A1}, ${V1}, 1, '${T0}', '${T0}') RETURNING id;
SQL
)"
run_race "acct_del_vs_upd" \
  "DELETE FROM auth.users WHERE id = '${U2}';" \
  "UPDATE private.game_sessions SET last_activity_at = '${T1}' WHERE id = '${GS_ACCT}';" \
  "Terminal game session"

echo "==> All 14 Phase 4C.5.1 concurrency scenarios passed; dropping disposable DB on exit"
