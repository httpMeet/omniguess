#!/usr/bin/env bash
set -euo pipefail

# Phase 4C.3.2 — Safe Concurrency, Lock-Contention & Isolation Enforcement Suite
#
# Guarantees:
# - Single mktemp -d directory holds all output files and FIFOs (no mktemp -u).
# - Unique per-run fixture IDs captured via INSERT ... RETURNING id.
# - Never deletes by fixed slug or truncates any application table.
# - Reports cleanup failures and removes all temp files & background PIDs on exit.
# - Mandatory lock-wait verification via pg_stat_activity for Scenarios A–D.
# - Enforces READ COMMITTED and asserts REPEATABLE READ / SERIALIZABLE reject
#   sensitive catalog mutations with SQLSTATE 0A000 while allowing reads & unrelated edits.

CONTAINER="supabase_db_omniguess"
PSQL=(docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -At)
RUN_ID="$(date +%s)-$$-$RANDOM"
TMP_DIR="$(mktemp -d)"

CREATED_ALIEN_IDS=()
CREATED_COLL_IDS=()
BG_PIDS=()

get_counts() {
  "${PSQL[@]}" <<'SQL'
SELECT format(
  'collections=%s species=%s planets=%s colors=%s abilities=%s aliens=%s alien_collections=%s alien_colors=%s alien_abilities=%s alien_media=%s profiles=%s guest_sessions=%s',
  (SELECT count(*) FROM public.collections),
  (SELECT count(*) FROM public.species),
  (SELECT count(*) FROM public.planets),
  (SELECT count(*) FROM public.colors),
  (SELECT count(*) FROM public.abilities),
  (SELECT count(*) FROM public.aliens),
  (SELECT count(*) FROM public.alien_collections),
  (SELECT count(*) FROM public.alien_colors),
  (SELECT count(*) FROM public.alien_abilities),
  (SELECT count(*) FROM public.alien_media),
  (SELECT count(*) FROM public.profiles),
  (SELECT count(*) FROM private.guest_sessions)
);
SQL
}

join_ids() {
  local IFS=,
  echo "$*"
}

wait_for_active_query() {
  local marker="$1"
  local attempts=0
  local found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${PSQL[@]}" <<SQL
SELECT count(*)
FROM pg_stat_activity
WHERE datname = current_database()
  AND state IN ('active', 'idle in transaction')
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    if [[ "$found" -ge 1 ]]; then
      return 0
    fi
    sleep 0.05
    attempts=$((attempts + 1))
  done
  echo "FAIL: Active holder query '${marker}' not observed within timeout" >&2
  return 1
}

wait_for_lock_waiter() {
  local marker="$1"
  local attempts=0
  local found=0
  while [[ "$attempts" -lt 60 ]]; do
    found="$("${PSQL[@]}" <<SQL
SELECT count(*)
FROM pg_stat_activity
WHERE datname = current_database()
  AND wait_event_type = 'Lock'
  AND query LIKE '%${marker}%'
  AND pid <> pg_backend_pid();
SQL
)"
    if [[ "$found" -ge 1 ]]; then
      return 0
    fi
    sleep 0.05
    attempts=$((attempts + 1))
  done
  echo "FAIL: Lock waiter for '${marker}' not observed within timeout" >&2
  return 1
}

assert_invariants() {
  local a_list c_list bad
  a_list="$(join_ids "${CREATED_ALIEN_IDS[@]}")"
  c_list="$(join_ids "${CREATED_COLL_IDS[@]}")"
  bad="$("${PSQL[@]}" <<SQL
WITH RECURSIVE walk (root_id, cur_id, depth) AS (
  SELECT id, base_alien_id, 1
  FROM public.aliens
  WHERE id IN (${a_list}) AND base_alien_id IS NOT NULL
  UNION ALL
  SELECT w.root_id, a.base_alien_id, w.depth + 1
  FROM walk AS w
  INNER JOIN public.aliens AS a ON a.id = w.cur_id
  WHERE a.base_alien_id IS NOT NULL AND w.depth < 100
)
SELECT (
  EXISTS (SELECT 1 FROM walk WHERE root_id = cur_id)
  OR EXISTS (
    SELECT 1
    FROM public.alien_collections AS ac
    INNER JOIN public.collections AS c ON c.id = ac.collection_id
    WHERE (ac.alien_id IN (${a_list}) OR ac.collection_id IN (${c_list}))
      AND c.is_combined = true
  )
);
SQL
)"
  if [[ "$bad" != "f" ]]; then
    echo "FAIL: Database invariant violated (cycle or combined membership detected)!" >&2
    exit 1
  fi
}

cleanup_records() {
  local rc=0
  if [[ "${#CREATED_ALIEN_IDS[@]}" -gt 0 || "${#CREATED_COLL_IDS[@]}" -gt 0 ]]; then
    local a_list c_list
    a_list="$(join_ids "${CREATED_ALIEN_IDS[@]:-}")"
    c_list="$(join_ids "${CREATED_COLL_IDS[@]:-}")"
    if [[ -n "$a_list" ]]; then
      "${PSQL[@]}" >/dev/null <<SQL || rc=1
DELETE FROM public.alien_collections WHERE alien_id IN (${a_list});
UPDATE public.aliens SET base_alien_id = NULL WHERE id IN (${a_list});
SQL
    fi
    if [[ -n "$c_list" ]]; then
      "${PSQL[@]}" >/dev/null <<SQL || rc=1
DELETE FROM public.alien_collections WHERE collection_id IN (${c_list});
SQL
    fi
    if [[ -n "$a_list" ]]; then
      "${PSQL[@]}" >/dev/null <<SQL || rc=1
DELETE FROM public.aliens WHERE id IN (${a_list});
SQL
    fi
    if [[ -n "$c_list" ]]; then
      "${PSQL[@]}" >/dev/null <<SQL || rc=1
DELETE FROM public.collections WHERE id IN (${c_list});
SQL
    fi
  fi
  return "$rc"
}

cleanup() {
  local exit_code=$?
  local cleanup_rc=0
  set +e

  # Unblock any background process waiting on a FIFO by terminating owned PIDs
  # with bounded shutdown (SIGTERM -> wait briefly -> SIGKILL).
  for pid in "${BG_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  local waited=0
  while [[ "$waited" -lt 20 ]]; do
    local alive=0
    for pid in "${BG_PIDS[@]:-}"; do
      if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
        alive=1
      fi
    done
    [[ "$alive" -eq 0 ]] && break
    sleep 0.05
    waited=$((waited + 1))
  done
  for pid in "${BG_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
    [[ -n "$pid" ]] && wait "$pid" 2>/dev/null || true
  done

  if ! cleanup_records; then
    echo "ERROR: Fixture cleanup failed!" >&2
    cleanup_rc=1
  else
    CREATED_ALIEN_IDS=()
    CREATED_COLL_IDS=()
  fi

  if [[ -d "$TMP_DIR" ]]; then
    if ! rm -rf "$TMP_DIR"; then
      echo "ERROR: Failed to remove temporary directory ${TMP_DIR}" >&2
      cleanup_rc=1
    fi
  fi

  if [[ "$exit_code" -ne 0 ]]; then
    exit "$exit_code"
  fi
  exit "$cleanup_rc"
}
trap cleanup EXIT

create_alien() {
  local label="$1"
  local var_name="$2"
  local id
  id="$("${PSQL[@]}" <<SQL
INSERT INTO public.aliens (slug, display_name, eligibility_status)
VALUES ('c4c32-${RUN_ID}-${label}', 'Conc ${label}', 'draft')
RETURNING id;
SQL
)"
  CREATED_ALIEN_IDS+=("$id")
  printf -v "$var_name" '%s' "$id"
}

create_collection() {
  local label="$1"
  local order_num="$2"
  local var_name="$3"
  local id
  id="$("${PSQL[@]}" <<SQL
INSERT INTO public.collections (
  slug, name, description, theme_id, release_year, display_order, is_combined, is_available
)
VALUES (
  'c4c32-${RUN_ID}-${label}', 'Conc ${label}', 'Disposable concurrency fixture',
  'classic', 2025, ${order_num}, false, false
)
RETURNING id;
SQL
)"
  CREATED_COLL_IDS+=("$id")
  printf -v "$var_name" '%s' "$id"
}

BASELINE="$(get_counts)"
echo "==> Baseline: ${BASELINE}"
echo "==> Temp dir: ${TMP_DIR}"

BASE_ORDER="$("${PSQL[@]}" -c "SELECT COALESCE(max(display_order), 100) + 100 FROM public.collections;")"

create_alien a ID_A
create_alien b ID_B
create_alien c ID_C
create_alien d ID_D
create_alien e ID_E
create_collection coll-c "$BASE_ORDER" ID_COLL_C
create_collection coll-d "$((BASE_ORDER + 1))" ID_COLL_D
create_collection coll-e "$((BASE_ORDER + 2))" ID_COLL_E

# ---------------------------------------------------------------------------
# Scenario A: Concurrent 2-node cycle (A->B vs B->A) under READ COMMITTED
# ---------------------------------------------------------------------------
echo "==> Scenario A: Concurrent A->B vs B->A (READ COMMITTED)"
S1_OUT="${TMP_DIR}/a1.out"; S2_OUT="${TMP_DIR}/a2.out"
FIFO_A="${TMP_DIR}/a.fifo"; mkfifo "$FIFO_A"

(
  {
    cat <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_SCENARIO_A */ UPDATE public.aliens SET base_alien_id = ${ID_B} WHERE id = ${ID_A};
SQL
    cat "$FIFO_A"
    echo "COMMIT;"
  } | "${PSQL[@]}" >"$S1_OUT" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active_query "HOLD_SCENARIO_A"

(
  "${PSQL[@]}" >"$S2_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_SCENARIO_A */ UPDATE public.aliens SET base_alien_id = ${ID_A} WHERE id = ${ID_B};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")

wait_for_lock_waiter "WAIT_SCENARIO_A"
echo "SELECT 1;" >"$FIFO_A"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "Transformation cycle detected" "$S2_OUT"; then
  echo "PASS: Scenario A (lock wait verified; TX1 committed, TX2 rejected with 23514)"
else
  echo "FAIL: Scenario A R1=$R1 R2=$R2"; cat "$S1_OUT"; cat "$S2_OUT"; exit 1
fi
assert_invariants
"${PSQL[@]}" >/dev/null -c "UPDATE public.aliens SET base_alien_id = NULL WHERE id IN (${ID_A}, ${ID_B});"

# ---------------------------------------------------------------------------
# Scenario B: Concurrent 3-node cycle (C->B pre-set, A->C vs B->A)
# ---------------------------------------------------------------------------
echo "==> Scenario B: Concurrent 3-node cycle (READ COMMITTED)"
"${PSQL[@]}" >/dev/null -c "UPDATE public.aliens SET base_alien_id = ${ID_B} WHERE id = ${ID_C};"
S1_OUT="${TMP_DIR}/b1.out"; S2_OUT="${TMP_DIR}/b2.out"
FIFO_B="${TMP_DIR}/b.fifo"; mkfifo "$FIFO_B"

(
  {
    cat <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_SCENARIO_B */ UPDATE public.aliens SET base_alien_id = ${ID_C} WHERE id = ${ID_A};
SQL
    cat "$FIFO_B"
    echo "COMMIT;"
  } | "${PSQL[@]}" >"$S1_OUT" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active_query "HOLD_SCENARIO_B"

(
  "${PSQL[@]}" >"$S2_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_SCENARIO_B */ UPDATE public.aliens SET base_alien_id = ${ID_A} WHERE id = ${ID_B};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")

wait_for_lock_waiter "WAIT_SCENARIO_B"
echo "SELECT 1;" >"$FIFO_B"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "Transformation cycle detected" "$S2_OUT"; then
  echo "PASS: Scenario B (lock wait verified; 3-node cycle rejected with 23514)"
else
  echo "FAIL: Scenario B R1=$R1 R2=$R2"; cat "$S1_OUT"; cat "$S2_OUT"; exit 1
fi
assert_invariants
"${PSQL[@]}" >/dev/null -c "UPDATE public.aliens SET base_alien_id = NULL WHERE id IN (${ID_A}, ${ID_B}, ${ID_C});"

# ---------------------------------------------------------------------------
# Scenario C: Collection becomes combined first vs direct membership INSERT
# ---------------------------------------------------------------------------
echo "==> Scenario C: Collection becomes combined vs membership INSERT"
S1_OUT="${TMP_DIR}/c1.out"; S2_OUT="${TMP_DIR}/c2.out"
FIFO_C="${TMP_DIR}/c.fifo"; mkfifo "$FIFO_C"

(
  {
    cat <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_SCENARIO_C */ UPDATE public.collections SET is_combined = true, release_year = NULL WHERE id = ${ID_COLL_C};
SQL
    cat "$FIFO_C"
    echo "COMMIT;"
  } | "${PSQL[@]}" >"$S1_OUT" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active_query "HOLD_SCENARIO_C"

(
  "${PSQL[@]}" >"$S2_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_SCENARIO_C */ INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${ID_A}, ${ID_COLL_C});
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")

wait_for_lock_waiter "WAIT_SCENARIO_C"
echo "SELECT 1;" >"$FIFO_C"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "directly to combined collection" "$S2_OUT"; then
  echo "PASS: Scenario C (lock wait verified; TX2 rejected direct membership)"
else
  echo "FAIL: Scenario C R1=$R1 R2=$R2"; cat "$S1_OUT"; cat "$S2_OUT"; exit 1
fi
assert_invariants

# ---------------------------------------------------------------------------
# Scenario D: Membership INSERT first vs is_combined = true
# ---------------------------------------------------------------------------
echo "==> Scenario D: Membership INSERT first vs is_combined = true"
S1_OUT="${TMP_DIR}/d1.out"; S2_OUT="${TMP_DIR}/d2.out"
FIFO_D="${TMP_DIR}/d.fifo"; mkfifo "$FIFO_D"

(
  {
    cat <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* HOLD_SCENARIO_D */ INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${ID_A}, ${ID_COLL_D});
SQL
    cat "$FIFO_D"
    echo "COMMIT;"
  } | "${PSQL[@]}" >"$S1_OUT" 2>&1
) &
P1=$!; BG_PIDS+=("$P1")
wait_for_active_query "HOLD_SCENARIO_D"

(
  "${PSQL[@]}" >"$S2_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
/* WAIT_SCENARIO_D */ UPDATE public.collections SET is_combined = true, release_year = NULL WHERE id = ${ID_COLL_D};
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")

wait_for_lock_waiter "WAIT_SCENARIO_D"
echo "SELECT 1;" >"$FIFO_D"

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -ne 0 ]] && grep -q "while direct alien memberships exist" "$S2_OUT"; then
  echo "PASS: Scenario D (lock wait verified; TX2 rejected combined toggle)"
else
  echo "FAIL: Scenario D R1=$R1 R2=$R2"; cat "$S1_OUT"; cat "$S2_OUT"; exit 1
fi
assert_invariants

# ---------------------------------------------------------------------------
# Scenario E: Concurrent valid operations both succeed
# ---------------------------------------------------------------------------
echo "==> Scenario E: Concurrent valid operations both succeed"
S1_OUT="${TMP_DIR}/e1.out"; S2_OUT="${TMP_DIR}/e2.out"

(
  "${PSQL[@]}" >"$S1_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
UPDATE public.aliens SET base_alien_id = ${ID_D} WHERE id = ${ID_E};
INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${ID_D}, ${ID_COLL_E});
COMMIT;
SQL
) &
P1=$!; BG_PIDS+=("$P1")

(
  "${PSQL[@]}" >"$S2_OUT" 2>&1 <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10s';
INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${ID_E}, ${ID_COLL_E});
COMMIT;
SQL
) &
P2=$!; BG_PIDS+=("$P2")

set +e; wait "$P1"; R1=$?; wait "$P2"; R2=$?; set -e
if [[ "$R1" -eq 0 && "$R2" -eq 0 ]]; then
  echo "PASS: Scenario E (both valid concurrent transactions committed)"
else
  echo "FAIL: Scenario E R1=$R1 R2=$R2"; cat "$S1_OUT"; cat "$S2_OUT"; exit 1
fi
assert_invariants
"${PSQL[@]}" >/dev/null -c "UPDATE public.aliens SET base_alien_id = NULL WHERE id = ${ID_E};"

# ---------------------------------------------------------------------------
# Isolation Enforcement: REPEATABLE READ & SERIALIZABLE rejected with 0A000
# Read-only SELECT and unrelated updates succeed under ALL THREE levels.
# ---------------------------------------------------------------------------
for ISO in "REPEATABLE READ" "SERIALIZABLE"; do
  echo "==> Isolation enforcement: ${ISO}"
  "${PSQL[@]}" <<SQL
BEGIN ISOLATION LEVEL ${ISO};
DO \$\$
DECLARE
  v_state text;
BEGIN
  -- 1. Sensitive base_alien_id update rejected with 0A000
  BEGIN
    UPDATE public.aliens SET base_alien_id = ${ID_B} WHERE id = ${ID_A};
    RAISE EXCEPTION 'Expected base_alien_id update under ${ISO} to fail';
  EXCEPTION WHEN feature_not_supported THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state <> '0A000' THEN RAISE EXCEPTION 'Expected 0A000, got %', v_state; END IF;
  END;

  -- 2. Sensitive alien_collections INSERT rejected with 0A000
  BEGIN
    INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (${ID_B}, ${ID_COLL_E});
    RAISE EXCEPTION 'Expected alien_collections INSERT under ${ISO} to fail';
  EXCEPTION WHEN feature_not_supported THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state <> '0A000' THEN RAISE EXCEPTION 'Expected 0A000, got %', v_state; END IF;
  END;

  -- 3. Sensitive collections.is_combined update rejected with 0A000
  BEGIN
    UPDATE public.collections SET is_combined = true, release_year = NULL WHERE id = ${ID_COLL_E};
    RAISE EXCEPTION 'Expected is_combined update under ${ISO} to fail';
  EXCEPTION WHEN feature_not_supported THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state <> '0A000' THEN RAISE EXCEPTION 'Expected 0A000, got %', v_state; END IF;
  END;

  -- 4. Unrelated SELECT & column updates remain functional
  PERFORM id FROM public.aliens WHERE id = ${ID_A};
  UPDATE public.aliens SET description = 'Updated under ${ISO}' WHERE id = ${ID_A};
  UPDATE public.collections SET description = 'Updated under ${ISO}' WHERE id = ${ID_COLL_E};
END;
\$\$;
COMMIT;
SQL
  echo "PASS: ${ISO} rejected all 3 sensitive mutations (0A000) and allowed reads & unrelated edits"
  assert_invariants
done

# Also verify READ COMMITTED SELECT & unrelated update
"${PSQL[@]}" >/dev/null <<SQL
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT id FROM public.aliens WHERE id = ${ID_A};
UPDATE public.aliens SET description = 'Updated under READ COMMITTED' WHERE id = ${ID_A};
COMMIT;
SQL
echo "PASS: READ COMMITTED reads and unrelated updates succeeded"

# Explicit cleanup + baseline check
if ! cleanup_records; then
  echo "FAIL: Explicit fixture cleanup failed" >&2
  exit 1
fi
CREATED_ALIEN_IDS=()
CREATED_COLL_IDS=()

AFTER="$(get_counts)"
echo "==> After cleanup: ${AFTER}"
if [[ "$BASELINE" != "$AFTER" ]]; then
  echo "FAIL: Database state drifted from baseline!" >&2
  exit 1
fi
echo "PASS: Post-test database state matches pre-test baseline exactly"
