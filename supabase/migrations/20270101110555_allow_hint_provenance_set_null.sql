-- Phase 4C.5 — Allow ON DELETE SET NULL on optional private.game_hint_usage.hint_id
--
-- Keeps id, session_id, hint_type, and revealed_at strictly immutable while allowing
-- the optional editorial provenance FK (`hint_id`) to clear to NULL when an editorial
-- `private.alien_hints` row is deleted.

CREATE OR REPLACE FUNCTION private.prevent_game_hint_usage_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
    OR NEW.session_id IS DISTINCT FROM OLD.session_id
    OR NEW.hint_type IS DISTINCT FROM OLD.hint_type
    OR NEW.revealed_at IS DISTINCT FROM OLD.revealed_at
    OR (NEW.hint_id IS DISTINCT FROM OLD.hint_id AND NEW.hint_id IS NOT NULL) THEN
    RAISE EXCEPTION 'Game hint usage % is immutable (only clearing hint_id to NULL on delete is allowed)',
      OLD.id
      USING ERRCODE = 'restrict_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_game_hint_usage_update()
  FROM PUBLIC, anon, authenticated;
