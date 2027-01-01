-- Phase 4D.2B — Secure Guest Identity RPC Foundation & Credential Retirement
--
-- Adds:
--   - private.guest_sessions.revoked_at (permanent retirement; prevents reactivation after
--     destination auth.users deletion nulls converted_user_id)
--   - Updated private.trg_anonymize_deleted_user() retiring converted guest credentials
--   - Dedicated restricted role omniguess_guest_definer (NOLOGIN, NOBYPASSRLS)
--   - 5 narrowly scoped trusted backend-only RPCs (EXECUTE granted ONLY to service_role):
--       1. public.create_guest_session(p_token_hash text)
--       2. public.resolve_guest_session(p_token_hash text)
--       3. public.renew_guest_session(p_token_hash text)
--       4. public.revoke_guest_session(p_token_hash text)
--       5. public.convert_guest_session_to_user(p_token_hash text, p_user_id uuid)

-- ---------------------------------------------------------------------------
-- 1. Permanent credential retirement column on private.guest_sessions
-- ---------------------------------------------------------------------------

ALTER TABLE private.guest_sessions
  ADD COLUMN revoked_at timestamptz;

ALTER TABLE private.guest_sessions
  ADD CONSTRAINT guest_sessions_revoked_after_created
    CHECK (revoked_at IS NULL OR revoked_at >= created_at);

-- Allow omniguess_definer to retire converted guest rows when destination auth.users is deleted.
GRANT SELECT (id, converted_user_id, revoked_at)
  ON TABLE private.guest_sessions TO omniguess_definer;
GRANT UPDATE (revoked_at)
  ON TABLE private.guest_sessions TO omniguess_definer;

CREATE POLICY guest_sessions_definer_select
  ON private.guest_sessions FOR SELECT TO omniguess_definer USING (true);
CREATE POLICY guest_sessions_definer_update
  ON private.guest_sessions FOR UPDATE TO omniguess_definer USING (true) WITH CHECK (true);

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
  -- Permanently retire converted guest credentials BEFORE converted_user_id is nulled.
  UPDATE private.guest_sessions AS g
  SET revoked_at = COALESCE(g.revoked_at, v_now)
  WHERE g.converted_user_id = OLD.id;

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

REVOKE CREATE ON SCHEMA private FROM omniguess_definer;

-- ---------------------------------------------------------------------------
-- 2. Dedicated restricted guest RPC role (NOLOGIN, NOBYPASSRLS)
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'omniguess_guest_definer') THEN
    CREATE ROLE omniguess_guest_definer
      NOLOGIN
      NOSUPERUSER
      NOCREATEDB
      NOCREATEROLE
      NOREPLICATION
      NOBYPASSRLS;
  END IF;
  EXECUTE pg_catalog.format('GRANT omniguess_guest_definer TO %I', current_user);
END;
$$;

REVOKE ALL ON SCHEMA private FROM omniguess_guest_definer;
GRANT USAGE ON SCHEMA private TO omniguess_guest_definer;
GRANT USAGE, CREATE ON SCHEMA public TO omniguess_guest_definer;

GRANT SELECT, INSERT, UPDATE (last_seen_at, expires_at, converted_user_id, revoked_at)
  ON TABLE private.guest_sessions TO omniguess_guest_definer;

GRANT SELECT (id, user_id, guest_session_id, mode, daily_challenge_id, is_anonymized, is_guest_origin, collection_id, target_alien_id, rule_version, dataset_version, status, guess_count, started_at, last_activity_at, completed_at, elapsed_ms)
  ON TABLE private.game_sessions TO omniguess_guest_definer;
GRANT UPDATE (user_id, guest_session_id)
  ON TABLE private.game_sessions TO omniguess_guest_definer;

GRANT SELECT (id, session_id, user_id, is_anonymized, is_eligible_for_global)
  ON TABLE private.game_results TO omniguess_guest_definer;
GRANT UPDATE (user_id)
  ON TABLE private.game_results TO omniguess_guest_definer;

GRANT SELECT (version, max_guesses)
  ON TABLE private.game_rule_versions TO omniguess_guest_definer;

-- Narrow RLS policies for omniguess_guest_definer (no BYPASSRLS).
CREATE POLICY guest_sessions_rpc_all
  ON private.guest_sessions FOR ALL TO omniguess_guest_definer USING (true) WITH CHECK (true);
CREATE POLICY game_sessions_guest_rpc_select
  ON private.game_sessions FOR SELECT TO omniguess_guest_definer USING (true);
CREATE POLICY game_sessions_guest_rpc_update
  ON private.game_sessions FOR UPDATE TO omniguess_guest_definer USING (true) WITH CHECK (true);
CREATE POLICY game_results_guest_rpc_select
  ON private.game_results FOR SELECT TO omniguess_guest_definer USING (true);
CREATE POLICY game_results_guest_rpc_update
  ON private.game_results FOR UPDATE TO omniguess_guest_definer USING (true) WITH CHECK (true);
CREATE POLICY game_rule_versions_guest_rpc_select
  ON private.game_rule_versions FOR SELECT TO omniguess_guest_definer USING (true);

-- ---------------------------------------------------------------------------
-- 3. Trusted backend-only guest identity RPCs (service_role EXECUTE ONLY)
-- ---------------------------------------------------------------------------

-- 3.1 Create guest identity from server-computed SHA-256 hex token digest
CREATE OR REPLACE FUNCTION public.create_guest_session(p_token_hash text)
RETURNS TABLE (guest_session_id uuid, expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := pg_catalog.now();
  v_exp timestamptz := v_now + interval '30 days';
  v_id uuid;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Invalid guest token digest format'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  INSERT INTO private.guest_sessions (token_hash, created_at, last_seen_at, expires_at)
  VALUES (p_token_hash, v_now, v_now, v_exp)
  RETURNING private.guest_sessions.id, private.guest_sessions.expires_at
  INTO v_id, v_exp;

  guest_session_id := v_id;
  expires_at := v_exp;
  RETURN NEXT;
END;
$$;

ALTER FUNCTION public.create_guest_session(text) OWNER TO omniguess_guest_definer;
REVOKE ALL ON FUNCTION public.create_guest_session(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_guest_session(text) TO service_role;

-- 3.2 Read-only guest identity resolution (never mutates DB or extends expiration)
CREATE OR REPLACE FUNCTION public.resolve_guest_session(p_token_hash text)
RETURNS TABLE (status text, guest_session_id uuid, expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.guest_sessions%ROWTYPE;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    status := 'invalid';
    guest_session_id := NULL;
    expires_at := NULL;
    RETURN NEXT;
    RETURN;
  END IF;

  SELECT *
  INTO v_row
  FROM private.guest_sessions AS g
  WHERE g.token_hash = p_token_hash;

  IF NOT FOUND THEN
    status := 'missing';
    guest_session_id := NULL;
    expires_at := NULL;
    RETURN NEXT;
    RETURN;
  END IF;

  IF v_row.revoked_at IS NOT NULL THEN
    status := 'revoked';
  ELSIF v_row.converted_user_id IS NOT NULL THEN
    status := 'converted';
  ELSIF v_row.expires_at <= pg_catalog.now() THEN
    status := 'expired';
  ELSE
    status := 'valid';
  END IF;

  guest_session_id := v_row.id;
  expires_at := v_row.expires_at;
  RETURN NEXT;
END;
$$;

ALTER FUNCTION public.resolve_guest_session(text) OWNER TO omniguess_guest_definer;
REVOKE ALL ON FUNCTION public.resolve_guest_session(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_guest_session(text) TO service_role;

-- 3.3 Atomic meaningful-activity sliding 30-day renewal
CREATE OR REPLACE FUNCTION public.renew_guest_session(p_token_hash text)
RETURNS TABLE (status text, guest_session_id uuid, expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.guest_sessions%ROWTYPE;
  v_now timestamptz := pg_catalog.now();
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

-- 3.4 Explicitly revoke / retire a guest credential
CREATE OR REPLACE FUNCTION public.revoke_guest_session(p_token_hash text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_updated integer;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RETURN false;
  END IF;

  UPDATE private.guest_sessions AS g
  SET revoked_at = COALESCE(g.revoked_at, pg_catalog.now())
  WHERE g.token_hash = p_token_hash;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated > 0;
END;
$$;

ALTER FUNCTION public.revoke_guest_session(text) OWNER TO omniguess_guest_definer;
REVOKE ALL ON FUNCTION public.revoke_guest_session(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_guest_session(text) TO service_role;

-- 3.5 Verified guest-to-account conversion (consistent lock order: guest_sessions -> game_sessions -> game_results)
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
  v_now timestamptz := pg_catalog.now();
  v_sess record;
  v_transferred integer := 0;
  v_skipped integer := 0;
  v_conflict boolean;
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

  IF v_guest.revoked_at IS NOT NULL THEN
    status := 'revoked';
    transferred_sessions := 0;
    skipped_conflicts := 0;
    RETURN NEXT;
    RETURN;
  END IF;

  IF v_guest.converted_user_id IS NOT NULL THEN
    IF v_guest.converted_user_id = p_user_id THEN
      -- Idempotent retry to the same destination account.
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

  -- Record verified conversion target BEFORE transferring sessions so
  -- validate_game_session_lifecycle() permits the ownership change.
  UPDATE private.guest_sessions AS g
  SET converted_user_id = p_user_id
  WHERE g.id = v_guest.id;

  -- Lock owned sessions in deterministic UUID order and transfer eligible ones.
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

    UPDATE private.game_sessions AS gs
    SET user_id = p_user_id, guest_session_id = NULL
    WHERE gs.id = v_sess.id;

    -- Keep retained game_results ownership in sync (is_guest_origin stays true,
    -- is_eligible_for_global stays false permanently).
    UPDATE private.game_results AS gr
    SET user_id = p_user_id
    WHERE gr.session_id = v_sess.id
      AND gr.is_anonymized = false;

    v_transferred := v_transferred + 1;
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

-- Drop temporary CREATE privilege on public after ownership transfers.
REVOKE CREATE ON SCHEMA public FROM omniguess_guest_definer;
