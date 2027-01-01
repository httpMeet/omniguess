-- Phase 4C.5 — Migration C: private.game_guesses & private.game_hint_usage
--
-- Key architecture decisions:
--   - `private.game_guesses` validates guessed_alien_id against the session's pinned
--     dataset_version (`private.alien_dataset_revisions`), blocks UPDATE (immutable),
--     and permits DELETE for the approved 90-day raw guess retention policy.
--   - `private.game_hint_usage.hint_id` is an OPTIONAL nullable provenance reference
--     (ON DELETE SET NULL) because the session's immutable dataset `hints_snapshot` is
--     the authoritative historical hint source.

-- ---------------------------------------------------------------------------
-- 1. private.game_guesses
-- ---------------------------------------------------------------------------

CREATE TABLE private.game_guesses (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  session_id uuid NOT NULL REFERENCES private.game_sessions (id) ON DELETE CASCADE,
  guessed_alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE RESTRICT,
  attempt_number smallint NOT NULL,
  is_correct boolean NOT NULL,
  comparison_snapshot jsonb NOT NULL,
  response_snapshot jsonb NOT NULL,
  idempotency_key uuid,
  submitted_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT game_guesses_session_alien_unique UNIQUE (session_id, guessed_alien_id),
  CONSTRAINT game_guesses_session_attempt_unique UNIQUE (session_id, attempt_number),
  CONSTRAINT game_guesses_attempt_range CHECK (attempt_number BETWEEN 1 AND 50),
  CONSTRAINT game_guesses_comparison_object CHECK (
    pg_catalog.jsonb_typeof(comparison_snapshot) = 'object'
  ),
  CONSTRAINT game_guesses_response_object CHECK (
    pg_catalog.jsonb_typeof(response_snapshot) = 'object'
  )
);

CREATE UNIQUE INDEX game_guesses_session_idempotency_uidx
  ON private.game_guesses (session_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

-- Raw guess history retention cleanup index (90-day post-completion policy).
CREATE INDEX game_guesses_submitted_at_idx
  ON private.game_guesses (submitted_at);

CREATE OR REPLACE FUNCTION private.validate_game_guess_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_dataset_version integer;
  v_target_alien_id bigint;
BEGIN
  SELECT gs.dataset_version, gs.target_alien_id
  INTO v_dataset_version, v_target_alien_id
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session % does not exist', NEW.session_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  -- Ensure guessed alien exists in the session's pinned dataset revision.
  IF NOT EXISTS (
    SELECT 1
    FROM private.alien_dataset_revisions AS r
    WHERE r.dataset_version = v_dataset_version
      AND r.alien_id = NEW.guessed_alien_id
  ) THEN
    RAISE EXCEPTION
      'Guessed alien % is not present in session dataset_version %',
      NEW.guessed_alien_id,
      v_dataset_version
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_guess_insert()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER game_guesses_validate_insert
  BEFORE INSERT ON private.game_guesses
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_game_guess_insert();

CREATE OR REPLACE FUNCTION private.prevent_game_guess_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Game guess % is immutable and cannot be updated', OLD.id
    USING ERRCODE = 'restrict_violation';
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_game_guess_update()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER game_guesses_immutable_update
  BEFORE UPDATE ON private.game_guesses
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_game_guess_update();

ALTER TABLE private.game_guesses ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.game_guesses FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.game_guesses', 'id');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. private.game_hint_usage
-- ---------------------------------------------------------------------------

CREATE TABLE private.game_hint_usage (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  session_id uuid NOT NULL REFERENCES private.game_sessions (id) ON DELETE CASCADE,
  -- Optional editorial provenance reference; immutable dataset hints_snapshot is authoritative.
  hint_id bigint REFERENCES private.alien_hints (id) ON DELETE SET NULL,
  hint_type text NOT NULL,
  revealed_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT game_hint_usage_session_type_unique UNIQUE (session_id, hint_type),
  CONSTRAINT game_hint_usage_type_valid CHECK (
    hint_type IN ('small', 'detailed', 'silhouette', 'first_letter')
  )
);

CREATE INDEX game_hint_usage_hint_id_idx
  ON private.game_hint_usage (hint_id)
  WHERE hint_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.validate_game_hint_usage_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_target_alien_id bigint;
  v_hint_alien_id bigint;
  v_hint_type text;
BEGIN
  SELECT gs.target_alien_id
  INTO v_target_alien_id
  FROM private.game_sessions AS gs
  WHERE gs.id = NEW.session_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session % does not exist', NEW.session_id
      USING ERRCODE = 'foreign_key_violation';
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

    IF v_hint_alien_id IS DISTINCT FROM v_target_alien_id THEN
      RAISE EXCEPTION 'Hint % belongs to alien %, not session target %',
        NEW.hint_id,
        v_hint_alien_id,
        v_target_alien_id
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

CREATE TRIGGER game_hint_usage_validate_insert
  BEFORE INSERT ON private.game_hint_usage
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_game_hint_usage_insert();

CREATE OR REPLACE FUNCTION private.prevent_game_hint_usage_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Game hint usage % is immutable and cannot be updated', OLD.id
    USING ERRCODE = 'restrict_violation';
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_game_hint_usage_update()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER game_hint_usage_immutable_update
  BEFORE UPDATE ON private.game_hint_usage
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_game_hint_usage_update();

ALTER TABLE private.game_hint_usage ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.game_hint_usage FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.game_hint_usage', 'id');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;
