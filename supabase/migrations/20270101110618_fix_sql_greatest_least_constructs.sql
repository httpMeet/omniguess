-- Phase 4C.5 — Replace pg_catalog.greatest/least with SQL GREATEST/LEAST keywords
--
-- In PostgreSQL, GREATEST() and LEAST() are SQL language constructs (like COALESCE),
-- not schema-qualified functions in pg_catalog.

CREATE OR REPLACE FUNCTION private.lock_alien_for_membership_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_first_id bigint;
  v_second_id bigint;
BEGIN
  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Direct collection membership mutations require READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

  IF TG_OP = 'INSERT' THEN
    PERFORM 1 FROM public.aliens AS a WHERE a.id = NEW.alien_id FOR UPDATE;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    PERFORM 1 FROM public.aliens AS a WHERE a.id = OLD.alien_id FOR UPDATE;
    RETURN OLD;
  ELSE
    IF OLD.alien_id = NEW.alien_id THEN
      PERFORM 1 FROM public.aliens AS a WHERE a.id = NEW.alien_id FOR UPDATE;
    ELSE
      v_first_id := LEAST(OLD.alien_id, NEW.alien_id);
      v_second_id := GREATEST(OLD.alien_id, NEW.alien_id);
      PERFORM 1 FROM public.aliens AS a WHERE a.id = v_first_id FOR UPDATE;
      PERFORM 1 FROM public.aliens AS a WHERE a.id = v_second_id FOR UPDATE;
    END IF;
    RETURN NEW;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION private.lock_alien_for_membership_change()
  FROM PUBLIC, anon, authenticated;

GRANT CREATE ON SCHEMA private TO omniguess_definer;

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
  WHERE gs.guest_session_id = OLD.id;

  RETURN OLD;
END;
$$;

ALTER FUNCTION private.trg_anonymize_deleted_guest() OWNER TO omniguess_definer;
REVOKE ALL ON FUNCTION private.trg_anonymize_deleted_guest() FROM PUBLIC, anon, authenticated;

REVOKE CREATE ON SCHEMA private FROM omniguess_definer;
