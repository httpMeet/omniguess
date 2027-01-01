-- Phase 4D.2B.1 — Guest RPC Concurrency & clock_timestamp() Expiration Hardening
--
-- Forward-only migration; does NOT modify previously applied migrations.
--   1. renew_guest_session() & convert_guest_session_to_user() evaluate expiration using
--      pg_catalog.clock_timestamp() AFTER acquiring the row lock.
--   2. convert_guest_session_to_user() wraps per-session transfer in a subtransaction catching
--      ONLY game_sessions_user_daily_uidx (concurrent daily creation race) and re-raising
--      any unrelated unique_violation or database error.

GRANT CREATE ON SCHEMA public TO omniguess_guest_definer;

CREATE OR REPLACE FUNCTION public.renew_guest_session(p_token_hash text)
RETURNS TABLE (status text, guest_session_id uuid, expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.guest_sessions%ROWTYPE;
  v_now timestamptz;
  v_new_last timestamptz;
  v_new_exp timestamptz;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    status := 'invalid';
    RETURN NEXT;
    RETURN;
  END IF;

  SELECT *
  INTO v_row
  FROM private.guest_sessions AS g
  WHERE g.token_hash = p_token_hash
  FOR UPDATE;

  IF NOT FOUND THEN
    status := 'missing';
    RETURN NEXT;
    RETURN;
  END IF;

  -- Evaluate expiration using wall-clock timestamp AFTER acquiring the row lock.
  v_now := pg_catalog.clock_timestamp();

  IF v_row.revoked_at IS NOT NULL THEN
    status := 'revoked';
    guest_session_id := v_row.id;
    expires_at := v_row.expires_at;
    RETURN NEXT;
    RETURN;
  END IF;

  IF v_row.converted_user_id IS NOT NULL THEN
    status := 'converted';
    guest_session_id := v_row.id;
    expires_at := v_row.expires_at;
    RETURN NEXT;
    RETURN;
  END IF;

  IF v_row.expires_at <= v_now THEN
    status := 'expired';
    guest_session_id := v_row.id;
    expires_at := v_row.expires_at;
    RETURN NEXT;
    RETURN;
  END IF;

  v_new_last := GREATEST(v_row.last_seen_at, v_now);
  v_new_exp := GREATEST(v_row.expires_at, v_new_last + interval '30 days');

  UPDATE private.guest_sessions AS g
  SET last_seen_at = v_new_last, expires_at = v_new_exp
  WHERE g.id = v_row.id;

  status := 'valid';
  guest_session_id := v_row.id;
  expires_at := v_new_exp;
  RETURN NEXT;
END;
$$;

ALTER FUNCTION public.renew_guest_session(text) OWNER TO omniguess_guest_definer;
REVOKE ALL ON FUNCTION public.renew_guest_session(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.renew_guest_session(text) TO service_role;

CREATE OR REPLACE FUNCTION public.convert_guest_session_to_user(
  p_token_hash text,
  p_user_id uuid
)
RETURNS TABLE (
  status text,
  transferred_sessions integer,
  skipped_conflicts integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_guest private.guest_sessions%ROWTYPE;
  v_now timestamptz;
  v_sess record;
  v_transferred integer := 0;
  v_skipped integer := 0;
  v_conflict boolean;
  v_con text;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    status := 'invalid';
    transferred_sessions := 0;
    skipped_conflicts := 0;
    RETURN NEXT;
    RETURN;
  END IF;

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Destination user_id is required'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  -- Lock guest identity BEFORE owned game_sessions.
  SELECT *
  INTO v_guest
  FROM private.guest_sessions AS g
  WHERE g.token_hash = p_token_hash
  FOR UPDATE;

  IF NOT FOUND THEN
    status := 'missing';
    transferred_sessions := 0;
    skipped_conflicts := 0;
    RETURN NEXT;
    RETURN;
  END IF;

  -- Evaluate expiration using wall-clock timestamp AFTER acquiring the row lock.
  v_now := pg_catalog.clock_timestamp();

  IF v_guest.revoked_at IS NOT NULL THEN
    status := 'revoked';
    transferred_sessions := 0;
    skipped_conflicts := 0;
    RETURN NEXT;
    RETURN;
  END IF;

  IF v_guest.converted_user_id IS NOT NULL THEN
    IF v_guest.converted_user_id = p_user_id THEN
      status := 'already_converted';
      transferred_sessions := 0;
      skipped_conflicts := 0;
      RETURN NEXT;
      RETURN;
    END IF;
    RAISE EXCEPTION 'Guest session already converted to a different account'
      USING ERRCODE = 'check_violation';
  END IF;

  IF v_guest.expires_at <= v_now THEN
    status := 'expired';
    transferred_sessions := 0;
    skipped_conflicts := 0;
    RETURN NEXT;
    RETURN;
  END IF;

  UPDATE private.guest_sessions AS g
  SET converted_user_id = p_user_id
  WHERE g.id = v_guest.id;

  FOR v_sess IN
    SELECT gs.id, gs.mode, gs.daily_challenge_id
    FROM private.game_sessions AS gs
    WHERE gs.guest_session_id = v_guest.id
      AND gs.is_anonymized = false
    ORDER BY gs.id
    FOR UPDATE
  LOOP
    v_conflict := false;
    IF v_sess.mode = 'daily' THEN
      SELECT EXISTS (
        SELECT 1
        FROM private.game_sessions AS existing
        WHERE existing.user_id = p_user_id
          AND existing.mode = 'daily'
          AND existing.daily_challenge_id = v_sess.daily_challenge_id
      )
      INTO v_conflict;
    END IF;

    IF v_conflict THEN
      v_skipped := v_skipped + 1;
      CONTINUE;
    END IF;

    -- Catch ONLY the concurrent registered-daily unique constraint race.
    BEGIN
      UPDATE private.game_sessions AS gs
      SET user_id = p_user_id, guest_session_id = NULL
      WHERE gs.id = v_sess.id;

      UPDATE private.game_results AS gr
      SET user_id = p_user_id
      WHERE gr.session_id = v_sess.id
        AND gr.is_anonymized = false;

      v_transferred := v_transferred + 1;
    EXCEPTION WHEN unique_violation THEN
      GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
      IF v_con = 'game_sessions_user_daily_uidx' THEN
        v_skipped := v_skipped + 1;
      ELSE
        RAISE;
      END IF;
    END;
  END LOOP;

  status := 'converted';
  transferred_sessions := v_transferred;
  skipped_conflicts := v_skipped;
  RETURN NEXT;
END;
$$;

ALTER FUNCTION public.convert_guest_session_to_user(text, uuid) OWNER TO omniguess_guest_definer;
REVOKE ALL ON FUNCTION public.convert_guest_session_to_user(text, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.convert_guest_session_to_user(text, uuid) TO service_role;

REVOKE CREATE ON SCHEMA public FROM omniguess_guest_definer;
