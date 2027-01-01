-- Phase 4C.5 — Migration D: private.game_results & anonymization triggers
--
-- Implements:
--   - Immutable completed round results (`final_score NOT NULL`, validated against pinned
--     `private.game_rule_versions.scoring_config` bounds & loss_score).
--   - Strict global leaderboard eligibility CHECK.
--   - ON DELETE RESTRICT on session_id so routine user/guest deletes cannot cascade away
--     completed historical statistics.
--   - Restricted `omniguess_definer` NOLOGIN/NOBYPASSRLS role owning narrowly scoped
--     BEFORE DELETE anonymization triggers on `auth.users` and `private.guest_sessions`.

-- ---------------------------------------------------------------------------
-- 1. private.game_results
-- ---------------------------------------------------------------------------

CREATE TABLE private.game_results (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES private.game_sessions (id) ON DELETE RESTRICT,
  user_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  is_anonymized boolean NOT NULL DEFAULT false,
  is_guest_origin boolean NOT NULL,
  is_eligible_for_global boolean NOT NULL DEFAULT false,
  collection_id bigint NOT NULL REFERENCES public.collections (id) ON DELETE RESTRICT,
  mode text NOT NULL,
  challenge_date date,
  is_won boolean NOT NULL,
  guesses_used smallint NOT NULL,
  hints_revealed smallint NOT NULL DEFAULT 0,
  elapsed_ms bigint NOT NULL,
  final_score integer NOT NULL,
  rule_version integer NOT NULL REFERENCES private.game_rule_versions (version) ON DELETE RESTRICT,
  completed_at timestamptz NOT NULL,
  CONSTRAINT game_results_session_id_unique UNIQUE (session_id),
  CONSTRAINT game_results_mode_valid CHECK (mode IN ('daily', 'unlimited')),
  CONSTRAINT game_results_mode_challenge_date CHECK (
    (mode = 'daily') = (challenge_date IS NOT NULL)
  ),
  CONSTRAINT game_results_guesses_range CHECK (guesses_used BETWEEN 1 AND 50),
  CONSTRAINT game_results_hints_non_negative CHECK (hints_revealed >= 0),
  CONSTRAINT game_results_elapsed_non_negative CHECK (elapsed_ms >= 0),
  CONSTRAINT game_results_anonymized_owner_check CHECK (
    (is_anonymized = false AND (user_id IS NOT NULL OR is_guest_origin = true))
    OR (is_anonymized = true AND user_id IS NULL)
  ),
  CONSTRAINT game_results_global_eligibility_check CHECK (
    is_eligible_for_global = false
    OR (
      user_id IS NOT NULL
      AND is_anonymized = false
      AND is_guest_origin = false
      AND mode = 'daily'
      AND is_won = true
      AND challenge_date IS NOT NULL
    )
  )
);

-- Competitive daily leaderboard index (exact approved D4 tie-breaker ordering).
CREATE INDEX game_results_global_leaderboard_idx
  ON private.game_results (
    collection_id,
    challenge_date,
    final_score DESC,
    guesses_used ASC,
    hints_revealed ASC,
    elapsed_ms ASC,
    completed_at ASC,
    id ASC
  )
  WHERE is_eligible_for_global = true;

-- Personal statistics & match history index.
CREATE INDEX game_results_user_completed_idx
  ON private.game_results (user_id, completed_at DESC)
  WHERE user_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.validate_game_result_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_session private.game_sessions%ROWTYPE;
  v_scoring jsonb;
  v_min_score integer;
  v_max_score integer;
  v_loss_score integer;
  v_expected_date date;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    -- Protect ALL immutable gameplay statistics; permit ONLY identity/anonymization updates.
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

    IF OLD.user_id IS NOT NULL
      AND NEW.user_id IS NOT NULL
      AND NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'Cannot reassign game_result % between different registered users', OLD.id
        USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
  END IF;

  -- INSERT validations: verify exact consistency with source completed session.
  SELECT *
  INTO v_session
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id;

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

  -- Validate score bounds against the pinned rule_version.scoring_config.
  SELECT rv.scoring_config
  INTO v_scoring
  FROM private.game_rule_versions AS rv
  WHERE rv.version = NEW.rule_version;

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

CREATE TRIGGER game_results_validate_integrity
  BEFORE INSERT OR UPDATE ON private.game_results
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_game_result_integrity();

ALTER TABLE private.game_results ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.game_results FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Restricted definer role & BEFORE DELETE anonymization triggers
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'omniguess_definer') THEN
    CREATE ROLE omniguess_definer
      NOLOGIN
      NOSUPERUSER
      NOCREATEDB
      NOCREATEROLE
      NOREPLICATION
      NOBYPASSRLS;
  END IF;
  -- Required on PostgreSQL 16+ before transferring function ownership to the restricted role.
  EXECUTE pg_catalog.format('GRANT omniguess_definer TO %I', current_user);
END;
$$;

REVOKE ALL ON SCHEMA private FROM omniguess_definer;
GRANT USAGE, CREATE ON SCHEMA private TO omniguess_definer;

GRANT SELECT (id, user_id, guest_session_id, status, started_at, last_activity_at, completed_at, elapsed_ms, is_anonymized)
  ON TABLE private.game_sessions TO omniguess_definer;
GRANT UPDATE (user_id, guest_session_id, status, completed_at, elapsed_ms, is_anonymized)
  ON TABLE private.game_sessions TO omniguess_definer;

GRANT SELECT (id, user_id, is_anonymized, is_eligible_for_global)
  ON TABLE private.game_results TO omniguess_definer;
GRANT UPDATE (user_id, is_anonymized, is_eligible_for_global)
  ON TABLE private.game_results TO omniguess_definer;

-- Narrow policies permitting omniguess_definer to anonymize rows without BYPASSRLS.
CREATE POLICY game_sessions_definer_select
  ON private.game_sessions FOR SELECT TO omniguess_definer USING (true);
CREATE POLICY game_sessions_definer_update
  ON private.game_sessions FOR UPDATE TO omniguess_definer USING (true) WITH CHECK (true);

CREATE POLICY game_results_definer_select
  ON private.game_results FOR SELECT TO omniguess_definer USING (true);
CREATE POLICY game_results_definer_update
  ON private.game_results FOR UPDATE TO omniguess_definer USING (true) WITH CHECK (true);

-- Anonymize registered user data BEFORE DELETE on auth.users.
CREATE OR REPLACE FUNCTION private.trg_anonymize_deleted_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := pg_catalog.now();
BEGIN
  UPDATE private.game_sessions AS gs
  SET
    status = CASE WHEN gs.status = 'active' THEN 'expired' ELSE gs.status END,
    completed_at = CASE
      WHEN gs.status = 'active' THEN pg_catalog.greatest(v_now, gs.last_activity_at)
      ELSE gs.completed_at
    END,
    elapsed_ms = CASE
      WHEN gs.status = 'active' THEN
        pg_catalog.greatest(
          0::bigint,
          pg_catalog.floor(
            EXTRACT(EPOCH FROM (pg_catalog.greatest(v_now, gs.last_activity_at) - gs.started_at)) * 1000
          )::bigint
        )
      ELSE gs.elapsed_ms
    END,
    user_id = NULL,
    is_anonymized = true
  WHERE gs.user_id = OLD.id;

  UPDATE private.game_results AS gr
  SET
    user_id = NULL,
    is_anonymized = true,
    is_eligible_for_global = false
  WHERE gr.user_id = OLD.id;

  RETURN OLD;
END;
$$;

ALTER FUNCTION private.trg_anonymize_deleted_user() OWNER TO omniguess_definer;
REVOKE ALL ON FUNCTION private.trg_anonymize_deleted_user() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER omniguess_anonymize_deleted_user
  BEFORE DELETE ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_anonymize_deleted_user();

-- Anonymize guest-owned sessions BEFORE DELETE on private.guest_sessions.
-- Does NOT touch converted registered sessions (where guest_session_id IS NULL).
CREATE OR REPLACE FUNCTION private.trg_anonymize_deleted_guest()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := pg_catalog.now();
BEGIN
  UPDATE private.game_sessions AS gs
  SET
    status = CASE WHEN gs.status = 'active' THEN 'expired' ELSE gs.status END,
    completed_at = CASE
      WHEN gs.status = 'active' THEN pg_catalog.greatest(v_now, gs.last_activity_at)
      ELSE gs.completed_at
    END,
    elapsed_ms = CASE
      WHEN gs.status = 'active' THEN
        pg_catalog.greatest(
          0::bigint,
          pg_catalog.floor(
            EXTRACT(EPOCH FROM (pg_catalog.greatest(v_now, gs.last_activity_at) - gs.started_at)) * 1000
          )::bigint
        )
      ELSE gs.elapsed_ms
    END,
    guest_session_id = NULL,
    is_anonymized = true
  WHERE gs.guest_session_id = OLD.id;

  RETURN OLD;
END;
$$;

ALTER FUNCTION private.trg_anonymize_deleted_guest() OWNER TO omniguess_definer;
REVOKE ALL ON FUNCTION private.trg_anonymize_deleted_guest() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER omniguess_anonymize_deleted_guest
  BEFORE DELETE ON private.guest_sessions
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_anonymize_deleted_guest();

-- Drop temporary CREATE privilege required only during ALTER FUNCTION ... OWNER TO.
REVOKE CREATE ON SCHEMA private FROM omniguess_definer;
