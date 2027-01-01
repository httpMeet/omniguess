-- Phase 4D.1 — Targeted Security Audit Hardening
--
-- Findings addressed:
--   1. Enable deny-by-default RLS on private.guest_sessions (brings schema to 21/21 RLS-enabled).
--      FORCE ROW LEVEL SECURITY is intentionally NOT enabled so owner/trusted maintenance works.
--   2. Enforce result-to-session ownership synchronization inside
--      private.validate_game_result_integrity() UPDATE path so game_results cannot be
--      independently anonymized or have user_id altered out of sync with game_sessions.

-- 1. Defense-in-depth RLS on private.guest_sessions (zero client policies).
ALTER TABLE private.guest_sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.guest_sessions FROM PUBLIC, anon, authenticated;

-- 2. Enforce result ownership synchronization on UPDATE.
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
  v_sess_user uuid;
  v_sess_anon boolean;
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

    -- Keep result ownership & anonymization synchronized with the owning session.
    IF NEW.user_id IS DISTINCT FROM OLD.user_id
      OR NEW.is_anonymized IS DISTINCT FROM OLD.is_anonymized THEN
      SELECT gs.user_id, gs.is_anonymized
      INTO v_sess_user, v_sess_anon
      FROM private.game_sessions AS gs
      WHERE gs.id = OLD.session_id
      FOR SHARE;

      IF NEW.is_anonymized IS DISTINCT FROM v_sess_anon
        OR NEW.user_id IS DISTINCT FROM v_sess_user THEN
        RAISE EXCEPTION
          'Result % ownership (user=%, anon=%) must match session % (user=%, anon=%)',
          OLD.id,
          NEW.user_id,
          NEW.is_anonymized,
          OLD.session_id,
          v_sess_user,
          v_sess_anon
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
    RAISE EXCEPTION 'Result hints_revealed (%) contradicts recorded hint usage count (%)',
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
