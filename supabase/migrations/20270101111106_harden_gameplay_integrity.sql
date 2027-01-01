-- Phase 4C.5.1 — Gameplay Ownership, Anonymization & Integrity Hardening
--
-- Forward-only migration; does NOT modify previously applied migrations.
--
-- Consistent lock order across gameplay operations (prevents deadlocks):
--   1. public.aliens (FOR UPDATE)           — catalog membership/snapshot ops
--   2. private.guest_sessions (FOR SHARE)   — guest conversion validation
--   3. private.game_sessions (FOR UPDATE)   — guesses, hints, results, transitions, anonymization
--   4. private.game_results                 — result writes / anonymization

-- ---------------------------------------------------------------------------
-- 1. Grant minimum extra column needed for guest result anonymization
-- ---------------------------------------------------------------------------

GRANT SELECT (session_id) ON TABLE private.game_results TO omniguess_definer;

-- Fix private.trg_anonymize_deleted_guest() to atomically anonymize BOTH
-- guest-owned game_sessions AND their associated retained game_results.
GRANT CREATE ON SCHEMA private TO omniguess_definer;

CREATE OR REPLACE FUNCTION private.trg_anonymize_deleted_guest()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := pg_catalog.now();
BEGIN
  WITH anonymized AS (
    UPDATE private.game_sessions AS gs
    SET
      status = CASE WHEN gs.status = 'active' THEN 'expired' ELSE gs.status END,
      completed_at = CASE
        WHEN gs.status = 'active' THEN GREATEST(v_now, gs.last_activity_at)
        ELSE gs.completed_at
      END,
      elapsed_ms = CASE
        WHEN gs.status = 'active' THEN
          GREATEST(
            0::bigint,
            pg_catalog.floor(
              EXTRACT(EPOCH FROM (GREATEST(v_now, gs.last_activity_at) - gs.started_at)) * 1000
            )::bigint
          )
        ELSE gs.elapsed_ms
      END,
      guest_session_id = NULL,
      is_anonymized = true
    WHERE gs.guest_session_id = OLD.id
    RETURNING gs.id
  )
  UPDATE private.game_results AS gr
  SET
    user_id = NULL,
    is_anonymized = true,
    is_eligible_for_global = false
  FROM anonymized AS a
  WHERE gr.session_id = a.id;

  RETURN OLD;
END;
$$;

ALTER FUNCTION private.trg_anonymize_deleted_guest() OWNER TO omniguess_definer;
REVOKE ALL ON FUNCTION private.trg_anonymize_deleted_guest() FROM PUBLIC, anon, authenticated;

REVOKE CREATE ON SCHEMA private FROM omniguess_definer;

-- ---------------------------------------------------------------------------
-- 2. Strict ownership transitions & lifecycle hardening
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.validate_game_session_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_is_published boolean;
  v_coll_slug text;
  v_is_combined boolean;
  v_snap_collections jsonb;
  v_max_guesses smallint;
  v_converted_user uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'active'
      OR NEW.guess_count <> 0
      OR NEW.completed_at IS NOT NULL
      OR NEW.elapsed_ms IS NOT NULL
      OR NEW.is_anonymized = true THEN
      RAISE EXCEPTION
        'New game session must start active with guess_count=0, completed_at=NULL, elapsed_ms=NULL, is_anonymized=false'
        USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.user_id IS NOT NULL AND NEW.is_guest_origin = true THEN
      RAISE EXCEPTION 'New registered game session cannot claim is_guest_origin=true'
        USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.mode = 'daily' THEN
      SELECT dc.is_published
      INTO v_is_published
      FROM private.daily_challenges AS dc
      WHERE dc.id = NEW.daily_challenge_id;

      IF NOT FOUND OR v_is_published IS NOT TRUE THEN
        RAISE EXCEPTION 'Daily session requires a published daily challenge (id=%)',
          NEW.daily_challenge_id
          USING ERRCODE = 'check_violation';
      END IF;
    ELSE
      SELECT c.slug, c.is_combined
      INTO v_coll_slug, v_is_combined
      FROM public.collections AS c
      WHERE c.id = NEW.collection_id;

      SELECT r.attribute_snapshot -> 'collections'
      INTO v_snap_collections
      FROM private.alien_dataset_revisions AS r
      WHERE r.dataset_version = NEW.dataset_version
        AND r.alien_id = NEW.target_alien_id;

      IF v_is_combined THEN
        IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
          OR pg_catalog.jsonb_array_length(v_snap_collections) < 1
          OR (v_snap_collections ? v_coll_slug) THEN
          RAISE EXCEPTION
            'Unlimited Master Control target % must have at least one primary collection in dataset_version %',
            NEW.target_alien_id,
            NEW.dataset_version
            USING ERRCODE = 'check_violation';
        END IF;
      ELSE
        IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
          OR NOT (v_snap_collections ? v_coll_slug) THEN
          RAISE EXCEPTION
            'Unlimited target % does not belong to collection "%" in dataset_version %',
            NEW.target_alien_id,
            v_coll_slug,
            NEW.dataset_version
            USING ERRCODE = 'check_violation';
        END IF;
      END IF;
    END IF;

    RETURN NEW;
  END IF;

  -- UPDATE validations:
  -- 1. Pinned identity & origin fields are strictly immutable.
  IF NEW.id IS DISTINCT FROM OLD.id
    OR NEW.collection_id IS DISTINCT FROM OLD.collection_id
    OR NEW.mode IS DISTINCT FROM OLD.mode
    OR NEW.daily_challenge_id IS DISTINCT FROM OLD.daily_challenge_id
    OR NEW.target_alien_id IS DISTINCT FROM OLD.target_alien_id
    OR NEW.rule_version IS DISTINCT FROM OLD.rule_version
    OR NEW.dataset_version IS DISTINCT FROM OLD.dataset_version
    OR NEW.started_at IS DISTINCT FROM OLD.started_at
    OR NEW.is_guest_origin IS DISTINCT FROM OLD.is_guest_origin THEN
    RAISE EXCEPTION 'Pinned identity and origin fields on game session % are immutable', OLD.id
      USING ERRCODE = 'check_violation';
  END IF;

  -- 2. Anonymized sessions cannot remain active.
  IF NEW.is_anonymized = true AND NEW.status = 'active' THEN
    RAISE EXCEPTION 'Anonymized game session % cannot remain active', OLD.id
      USING ERRCODE = 'check_violation';
  END IF;

  -- 3. Strict ownership transition matrix.
  IF OLD.is_anonymized = true THEN
    IF NEW.is_anonymized = false
      OR NEW.user_id IS NOT NULL
      OR NEW.guest_session_id IS NOT NULL THEN
      RAISE EXCEPTION 'Anonymization on game session % is irreversible', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;
  ELSIF OLD.user_id IS NOT NULL THEN
    IF NEW.guest_session_id IS NOT NULL THEN
      RAISE EXCEPTION 'Cannot switch registered game session % back to guest ownership', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.user_id IS NOT NULL AND NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'Cannot reassign game session % between different registered users', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;
  ELSIF OLD.guest_session_id IS NOT NULL THEN
    IF NEW.guest_session_id IS NOT NULL
      AND NEW.guest_session_id IS DISTINCT FROM OLD.guest_session_id THEN
      RAISE EXCEPTION 'Cannot reassign game session % between different guest identities', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;
    -- Guest-to-account conversion requires verified private.guest_sessions.converted_user_id.
    IF NEW.user_id IS NOT NULL AND NEW.guest_session_id IS NULL THEN
      SELECT g.converted_user_id
      INTO v_converted_user
      FROM private.guest_sessions AS g
      WHERE g.id = OLD.guest_session_id
      FOR SHARE;

      IF v_converted_user IS DISTINCT FROM NEW.user_id THEN
        RAISE EXCEPTION
          'Unverified guest-to-account conversion on session % (guest % not converted to user %)',
          OLD.id,
          OLD.guest_session_id,
          NEW.user_id
          USING ERRCODE = 'check_violation';
      END IF;
    END IF;
  END IF;

  -- 4. Lifecycle transition rules.
  IF OLD.status <> 'active' THEN
    IF NEW.status IS DISTINCT FROM OLD.status
      OR NEW.guess_count IS DISTINCT FROM OLD.guess_count
      OR NEW.last_activity_at IS DISTINCT FROM OLD.last_activity_at
      OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
      OR NEW.elapsed_ms IS DISTINCT FROM OLD.elapsed_ms THEN
      RAISE EXCEPTION 'Terminal game session % (status=%) gameplay fields are immutable',
        OLD.id,
        OLD.status
        USING ERRCODE = 'check_violation';
    END IF;
  ELSE
    IF NEW.guess_count < OLD.guess_count THEN
      RAISE EXCEPTION 'guess_count cannot decrease on game session %', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.last_activity_at < OLD.last_activity_at THEN
      RAISE EXCEPTION 'last_activity_at cannot move backward on game session %', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    SELECT rv.max_guesses
    INTO v_max_guesses
    FROM private.game_rule_versions AS rv
    WHERE rv.version = NEW.rule_version;

    IF NEW.guess_count > v_max_guesses THEN
      RAISE EXCEPTION 'guess_count (%) exceeds rule_version % max_guesses (%)',
        NEW.guess_count,
        NEW.rule_version,
        v_max_guesses
        USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.status IN ('won', 'lost') AND NEW.guess_count < 1 THEN
      RAISE EXCEPTION 'Session % cannot transition to "%" with guess_count=0',
        OLD.id,
        NEW.status
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_session_lifecycle()
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Guess insert integrity (locked session, active, eligibility, is_correct)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.validate_game_guess_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_session private.game_sessions%ROWTYPE;
  v_max_guesses smallint;
  v_coll_slug text;
  v_is_combined boolean;
  v_snap_collections jsonb;
BEGIN
  SELECT *
  INTO v_session
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session % does not exist', NEW.session_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_session.status <> 'active' OR v_session.is_anonymized = true THEN
    RAISE EXCEPTION 'Cannot submit guess to non-active or anonymized session % (status=%)',
      NEW.session_id,
      v_session.status
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT rv.max_guesses
  INTO v_max_guesses
  FROM private.game_rule_versions AS rv
  WHERE rv.version = v_session.rule_version;

  IF NEW.attempt_number > v_max_guesses THEN
    RAISE EXCEPTION 'attempt_number (%) exceeds rule_version % max_guesses (%)',
      NEW.attempt_number,
      v_session.rule_version,
      v_max_guesses
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.is_correct IS DISTINCT FROM (NEW.guessed_alien_id = v_session.target_alien_id) THEN
    RAISE EXCEPTION 'Guess is_correct (%) contradicts target match for alien %',
      NEW.is_correct,
      NEW.guessed_alien_id
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT r.attribute_snapshot -> 'collections'
  INTO v_snap_collections
  FROM private.alien_dataset_revisions AS r
  WHERE r.dataset_version = v_session.dataset_version
    AND r.alien_id = NEW.guessed_alien_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Guessed alien % is not present in session dataset_version %',
      NEW.guessed_alien_id,
      v_session.dataset_version
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  SELECT c.slug, c.is_combined
  INTO v_coll_slug, v_is_combined
  FROM public.collections AS c
  WHERE c.id = v_session.collection_id;

  IF v_is_combined THEN
    IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
      OR pg_catalog.jsonb_array_length(v_snap_collections) < 1
      OR (v_snap_collections ? v_coll_slug) THEN
      RAISE EXCEPTION 'Guessed alien % is not eligible for Master Control in dataset_version %',
        NEW.guessed_alien_id,
        v_session.dataset_version
        USING ERRCODE = 'check_violation';
    END IF;
  ELSE
    IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
      OR NOT (v_snap_collections ? v_coll_slug) THEN
      RAISE EXCEPTION 'Guessed alien % does not belong to collection "%" in dataset_version %',
        NEW.guessed_alien_id,
        v_coll_slug,
        v_session.dataset_version
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_guess_insert()
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Hint usage integrity (locked session, active, snapshot + rule check)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.validate_game_hint_usage_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_session private.game_sessions%ROWTYPE;
  v_threshold jsonb;
  v_hint_payload jsonb;
  v_hint_alien_id bigint;
  v_hint_type text;
BEGIN
  SELECT *
  INTO v_session
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session % does not exist', NEW.session_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_session.status <> 'active' OR v_session.is_anonymized = true THEN
    RAISE EXCEPTION 'Cannot reveal hint on non-active or anonymized session % (status=%)',
      NEW.session_id,
      v_session.status
      USING ERRCODE = 'check_violation';
  END IF;

  -- Check hint is enabled in the pinned rule version (non-null threshold).
  SELECT rv.hint_thresholds -> NEW.hint_type
  INTO v_threshold
  FROM private.game_rule_versions AS rv
  WHERE rv.version = v_session.rule_version;

  IF v_threshold IS NULL OR pg_catalog.jsonb_typeof(v_threshold) = 'null' THEN
    RAISE EXCEPTION 'Hint type "%" is disabled in rule_version %',
      NEW.hint_type,
      v_session.rule_version
      USING ERRCODE = 'check_violation';
  END IF;

  -- Check authoritative immutable hints_snapshot has non-null valid payload.
  SELECT r.hints_snapshot -> NEW.hint_type
  INTO v_hint_payload
  FROM private.alien_dataset_revisions AS r
  WHERE r.dataset_version = v_session.dataset_version
    AND r.alien_id = v_session.target_alien_id;

  IF v_hint_payload IS NULL
    OR pg_catalog.jsonb_typeof(v_hint_payload) <> 'string'
    OR pg_catalog.btrim(v_hint_payload #>> '{}') = '' THEN
    RAISE EXCEPTION 'Hint type "%" is missing or null in dataset_version % snapshot for target %',
      NEW.hint_type,
      v_session.dataset_version,
      v_session.target_alien_id
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.hint_id IS NOT NULL THEN
    SELECT h.alien_id, h.hint_type
    INTO v_hint_alien_id, v_hint_type
    FROM private.alien_hints AS h
    WHERE h.id = NEW.hint_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Referenced alien_hint % does not exist', NEW.hint_id
        USING ERRCODE = 'foreign_key_violation';
    END IF;

    IF v_hint_alien_id IS DISTINCT FROM v_session.target_alien_id THEN
      RAISE EXCEPTION 'Hint % belongs to alien %, not session target %',
        NEW.hint_id,
        v_hint_alien_id,
        v_session.target_alien_id
        USING ERRCODE = 'check_violation';
    END IF;

    IF v_hint_type IS DISTINCT FROM NEW.hint_type THEN
      RAISE EXCEPTION 'Hint % has type "%", expected "%"',
        NEW.hint_id,
        v_hint_type,
        NEW.hint_type
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_hint_usage_insert()
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Result consistency & eligibility protection
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.validate_game_result_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_session private.game_sessions%ROWTYPE;
  v_max_guesses smallint;
  v_hint_thresholds jsonb;
  v_enabled_hints integer;
  v_actual_hints integer;
  v_scoring jsonb;
  v_min_score integer;
  v_max_score integer;
  v_loss_score integer;
  v_expected_date date;
  v_session_user uuid;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.id IS DISTINCT FROM OLD.id
      OR NEW.session_id IS DISTINCT FROM OLD.session_id
      OR NEW.collection_id IS DISTINCT FROM OLD.collection_id
      OR NEW.mode IS DISTINCT FROM OLD.mode
      OR NEW.challenge_date IS DISTINCT FROM OLD.challenge_date
      OR NEW.is_won IS DISTINCT FROM OLD.is_won
      OR NEW.guesses_used IS DISTINCT FROM OLD.guesses_used
      OR NEW.hints_revealed IS DISTINCT FROM OLD.hints_revealed
      OR NEW.elapsed_ms IS DISTINCT FROM OLD.elapsed_ms
      OR NEW.final_score IS DISTINCT FROM OLD.final_score
      OR NEW.rule_version IS DISTINCT FROM OLD.rule_version
      OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
      OR NEW.is_guest_origin IS DISTINCT FROM OLD.is_guest_origin THEN
      RAISE EXCEPTION 'Immutable gameplay statistics on game_result % cannot be modified', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    IF OLD.is_anonymized = true AND NEW.is_anonymized = false THEN
      RAISE EXCEPTION 'Anonymization on game_result % is irreversible', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    IF OLD.is_eligible_for_global = false AND NEW.is_eligible_for_global = true THEN
      RAISE EXCEPTION 'Cannot promote game_result % to global eligibility via UPDATE', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.is_anonymized = true AND (NEW.user_id IS NOT NULL OR NEW.is_eligible_for_global = true) THEN
      RAISE EXCEPTION 'Anonymized game_result % must have user_id=NULL and is_eligible_for_global=false', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    IF OLD.user_id IS NOT NULL
      AND NEW.user_id IS NOT NULL
      AND NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'Cannot reassign game_result % between different registered users', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    -- Guest result NULL -> user_id transition allowed ONLY when matching converted session owner.
    IF OLD.user_id IS NULL AND NEW.user_id IS NOT NULL THEN
      SELECT gs.user_id
      INTO v_session_user
      FROM private.game_sessions AS gs
      WHERE gs.id = OLD.session_id
      FOR SHARE;

      IF v_session_user IS DISTINCT FROM NEW.user_id THEN
        RAISE EXCEPTION 'Result % user_id (%) does not match owning session user_id (%)',
          OLD.id,
          NEW.user_id,
          v_session_user
          USING ERRCODE = 'check_violation';
      END IF;
    END IF;

    RETURN NEW;
  END IF;

  -- INSERT validations: lock source session FOR UPDATE.
  SELECT *
  INTO v_session
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session % does not exist', NEW.session_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_session.status NOT IN ('won', 'lost') THEN
    RAISE EXCEPTION
      'Cannot record scored result for session % with status "%" (must be won or lost)',
      NEW.session_id,
      v_session.status
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.is_won IS DISTINCT FROM (v_session.status = 'won') THEN
    RAISE EXCEPTION 'Result is_won (%) contradicts session status (%)',
      NEW.is_won,
      v_session.status
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.user_id IS DISTINCT FROM v_session.user_id
    OR NEW.is_anonymized IS DISTINCT FROM v_session.is_anonymized
    OR NEW.is_guest_origin IS DISTINCT FROM v_session.is_guest_origin
    OR NEW.collection_id IS DISTINCT FROM v_session.collection_id
    OR NEW.mode IS DISTINCT FROM v_session.mode
    OR NEW.guesses_used IS DISTINCT FROM v_session.guess_count
    OR NEW.elapsed_ms IS DISTINCT FROM v_session.elapsed_ms
    OR NEW.rule_version IS DISTINCT FROM v_session.rule_version
    OR NEW.completed_at IS DISTINCT FROM v_session.completed_at THEN
    RAISE EXCEPTION 'Result metadata does not match source game session %', NEW.session_id
      USING ERRCODE = 'check_violation';
  END IF;

  IF v_session.mode = 'daily' THEN
    SELECT dc.challenge_date
    INTO v_expected_date
    FROM private.daily_challenges AS dc
    WHERE dc.id = v_session.daily_challenge_id;

    IF NEW.challenge_date IS DISTINCT FROM v_expected_date THEN
      RAISE EXCEPTION 'Daily result challenge_date (%) does not match challenge (%)',
        NEW.challenge_date,
        v_expected_date
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  SELECT rv.max_guesses, rv.hint_thresholds, rv.scoring_config
  INTO v_max_guesses, v_hint_thresholds, v_scoring
  FROM private.game_rule_versions AS rv
  WHERE rv.version = NEW.rule_version;

  IF NEW.guesses_used > v_max_guesses THEN
    RAISE EXCEPTION 'Result guesses_used (%) exceeds rule_version % max_guesses (%)',
      NEW.guesses_used,
      NEW.rule_version,
      v_max_guesses
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_actual_hints
  FROM private.game_hint_usage AS ghu
  WHERE ghu.session_id = NEW.session_id;

  IF NEW.hints_revealed <> v_actual_hints THEN
    RAISE EXCEPTION 'Result hints_revealed (%) does not match recorded hint usage count (%)',
      NEW.hints_revealed,
      v_actual_hints
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_enabled_hints
  FROM pg_catalog.jsonb_each(v_hint_thresholds) AS kv(k, v)
  WHERE pg_catalog.jsonb_typeof(kv.v) <> 'null';

  IF NEW.hints_revealed > v_enabled_hints THEN
    RAISE EXCEPTION 'Result hints_revealed (%) exceeds enabled hints (%) in rule_version %',
      NEW.hints_revealed,
      v_enabled_hints,
      NEW.rule_version
      USING ERRCODE = 'check_violation';
  END IF;

  v_min_score := (v_scoring ->> 'minimum_score')::integer;
  v_max_score := (v_scoring ->> 'maximum_score')::integer;
  v_loss_score := (v_scoring ->> 'loss_score')::integer;

  IF NEW.final_score < v_min_score OR NEW.final_score > v_max_score THEN
    RAISE EXCEPTION 'Result final_score (%) is outside rule_version % bounds (%..%)',
      NEW.final_score,
      NEW.rule_version,
      v_min_score,
      v_max_score
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.is_won = false AND NEW.final_score <> v_loss_score THEN
    RAISE EXCEPTION 'Lost game result final_score (%) must match rule_version % loss_score (%)',
      NEW.final_score,
      NEW.rule_version,
      v_loss_score
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_result_integrity()
  FROM PUBLIC, anon, authenticated;
