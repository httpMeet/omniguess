#!/usr/bin/env bash
set -euo pipefail

# Phase 4D.2B.1 — Real Guest Identity Concurrency Suite (Disposable Local DB)
#
# Replays ALL migrations in an isolated temporary database inside supabase_db_omniguess.
# Tests real parallel PostgreSQL connections with mandatory pg_stat_activity lock waits:
#   A. Two simultaneous renewals (monotonic expires_at)
#   B. Renewal versus revocation
#   C. Renewal versus conversion
#   D. Two conversions to the same account (idempotent)
#   E. Two conversions to different accounts (second rejected)
#   F. Conversion versus concurrent registered daily game creation
#   G. Conversion versus guest deletion
#   H. Conversion versus destination account deletion
#   I. Expiration while waiting for a row lock (clock_timestamp())

CONTAINER="supabase_db_omniguess"
RUN_ID="$(date +%s)_$$_${RANDOM}"
TEST_DB="omniguess_t4d2b_${RUN_ID}"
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

run_pair() {
  local label="$1" sql_a="$2" sql_b="$3" expect_rb="$4" expect_b="$5"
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
  if [[ "$ra" -eq 0 && "$rb" -eq "$expect_rb" ]] && grep -q "$expect_b" "$ob"; then
    echo "PASS: ${label} (ra=${ra}, rb=${rb}, lock wait verified; output matched '${expect_b}')"
  else
    echo "FAIL: ${label} ra=${ra} rb=${rb} (expected rb=${expect_rb})"; cat "$oa"; cat "$ob"; exit 1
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

U1="00000000-0000-0000-0000-00000004d201"
U2="00000000-0000-0000-0000-00000004d202"
HA="$(printf 'a%.0s' {1..64})"
HB="$(printf 'b%.0s' {1..64})"
HC="$(printf 'c%.0s' {1..64})"
HD="$(printf 'd%.0s' {1..64})"
HE="$(printf 'e%.0s' {1..64})"
HF="$(printf 'f%.0s' {1..64})"
HG="$(printf '1%.0s' {1..64})"
HH="$(printf '2%.0s' {1..64})"
HI="$(printf '3%.0s' {1..64})"

FIX="$("${TEST_PSQL[@]}" <<SQL
INSERT INTO auth.users (id, email) VALUES ('${U1}', 'g1@example.invalid'), ('${U2}', 'g2@example.invalid');
WITH c AS (SELECT id FROM public.collections WHERE slug = 'classic'),
     r AS (SELECT version FROM private.game_rule_versions WHERE is_active = true),
     a1 AS (INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('gd-a1', 'GD A1', 'eligible') RETURNING id),
     m1 AS (INSERT INTO public.alien_collections (alien_id, collection_id) SELECT a1.id, c.id FROM a1, c)
SELECT c.id, r.version, a1.id FROM c, r, a1;
SQL
)"
IFS='|' read -r COLL V1 A1 <<<"$FIX"

"${TEST_PSQL[@]}" >/dev/null <<SQL
INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
VALUES (1, ${A1}, '{"slug":"gd-a1","display_name":"GD A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
VALUES (${COLL}, '2098-10-01', ${A1}, 1, ${V1}, true);
SQL
DC="$("${TEST_PSQL[@]}" -c "SELECT id FROM private.daily_challenges WHERE challenge_date = '2098-10-01';")"

for h in "$HA" "$HB" "$HC" "$HD" "$HE" "$HF" "$HG" "$HH" "$HI"; do
  "${TEST_PSQL[@]}" >/dev/null -c "SELECT * FROM public.create_guest_session('${h}');"
done

# A. Two simultaneous renewals
run_pair "A_two_renewals" \
  "SELECT * FROM public.renew_guest_session('${HA}');" \
  "SELECT * FROM public.renew_guest_session('${HA}');" \
  0 "valid|"

# B. Renewal versus revocation
run_pair "B_renew_vs_revoke" \
  "SELECT public.revoke_guest_session('${HB}');" \
  "SELECT * FROM public.renew_guest_session('${HB}');" \
  0 "revoked|"

# C. Renewal versus conversion
run_pair "C_renew_vs_convert" \
  "SELECT * FROM public.convert_guest_session_to_user('${HC}', '${U1}');" \
  "SELECT * FROM public.renew_guest_session('${HC}');" \
  0 "converted|"

# D. Two conversions to same account (idempotent)
run_pair "D_two_conv_same_user" \
  "SELECT * FROM public.convert_guest_session_to_user('${HD}', '${U1}');" \
  "SELECT * FROM public.convert_guest_session_to_user('${HD}', '${U1}');" \
  0 "already_converted|"

# E. Two conversions to different accounts (second rejected with exit 3)
run_pair "E_two_conv_diff_user" \
  "SELECT * FROM public.convert_guest_session_to_user('${HE}', '${U1}');" \
  "SELECT * FROM public.convert_guest_session_to_user('${HE}', '${U2}');" \
  3 "different account"

# F. Conversion starts FIRST vs concurrent registered daily creation
GF_ID="$("${TEST_PSQL[@]}" -c "SELECT id FROM private.guest_sessions WHERE token_hash = '${HF}';")"
"${TEST_PSQL[@]}" >/dev/null -c "INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version) VALUES ('${GF_ID}', true, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1);"
run_pair "F_conv_vs_reg_daily" \
  "SELECT * FROM public.convert_guest_session_to_user('${HF}', '${U1}');" \
  "INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version) VALUES ('${U1}', false, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1);" \
  3 "game_sessions_user_daily_uidx"

# F-reverse: Registered daily creation starts FIRST vs guest conversion (daily skipped, unlimited transferred!)
HFR="$(printf '4%.0s' {1..64})"
U3="00000000-0000-0000-0000-00000004d203"
"${TEST_PSQL[@]}" >/dev/null -c "INSERT INTO auth.users (id, email) VALUES ('${U3}', 'g3@example.invalid');"
"${TEST_PSQL[@]}" >/dev/null -c "SELECT * FROM public.create_guest_session('${HFR}');"
GFR_ID="$("${TEST_PSQL[@]}" -c "SELECT id FROM private.guest_sessions WHERE token_hash = '${HFR}';")"
"${TEST_PSQL[@]}" >/dev/null -c "INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version) VALUES ('${GFR_ID}', true, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1);"
"${TEST_PSQL[@]}" >/dev/null -c "INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version) VALUES ('${GFR_ID}', true, ${COLL}, 'unlimited', ${A1}, ${V1}, 1);"
run_pair "F_rev_reg_daily_vs_conv" \
  "INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version) VALUES ('${U3}', false, ${COLL}, 'daily', ${DC}, ${A1}, ${V1}, 1);" \
  "SELECT * FROM public.convert_guest_session_to_user('${HFR}', '${U3}');" \
  0 "converted|1|1"

# G. Conversion versus guest deletion
run_pair "G_conv_vs_guest_del" \
  "DELETE FROM private.guest_sessions WHERE token_hash = '${HG}';" \
  "SELECT * FROM public.convert_guest_session_to_user('${HG}', '${U2}');" \
  0 "missing|"

# H. Conversion versus destination account deletion
run_pair "H_conv_vs_acct_del" \
  "DELETE FROM auth.users WHERE id = '${U2}';" \
  "SELECT * FROM public.convert_guest_session_to_user('${HH}', '${U2}');" \
  3 "violates foreign key"

# I. Expiration while waiting on row lock (clock_timestamp() re-evaluates AFTER acquiring lock!)
"${TEST_PSQL[@]}" >/dev/null -c "UPDATE private.guest_sessions SET expires_at = clock_timestamp() + interval '0.4 seconds' WHERE token_hash = '${HI}';"
F_I="${TMP_DIR}/i.fifo"; mkfifo "$F_I"
OA="${TMP_DIR}/i_a.out"; OB="${TMP_DIR}/i_b.out"
(
  {
    cat <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_I_exp */ SELECT id FROM private.guest_sessions WHERE token_hash = '${HI}' FOR UPDATE;
SQL
    cat "$F_I"; echo "COMMIT;"
  } | "${TEST_PSQL[@]}" >"$OA" 2>&1
) &
PA=$!; BG_PIDS+=("$PA")
wait_for_active "HOLD_I_exp"
(
  "${TEST_PSQL[@]}" >"$OB" 2>&1 <<SQL
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_I_exp */ SELECT * FROM public.renew_guest_session('${HI}');
COMMIT;
SQL
) &
PB=$!; BG_PIDS+=("$PB")
wait_for_lock "WAIT_I_exp"
sleep 0.65
echo "SELECT 1;" >"$F_I"
set +e; wait "$PA"; RA=$?; wait "$PB"; RB=$?; set -e
if [[ "$RA" -eq 0 && "$RB" -eq 0 ]] && grep -q "expired|" "$OB"; then
  echo "PASS: I_expire_during_lock_wait (clock_timestamp() detected expiry after lock release)"
else
  echo "FAIL: I_expire_during_lock_wait ra=$RA rb=$RB"; cat "$OA"; cat "$OB"; exit 1
fi

echo "==> All 9 Phase 4D.2B.1 guest concurrency scenarios passed; dropping disposable DB on exit"
