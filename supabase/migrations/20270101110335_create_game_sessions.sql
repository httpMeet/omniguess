-- Phase 4C.5 — Migration B: private.game_sessions
--
-- Implements:
--   - Exact 3-state ownership model (Registered, Guest, Anonymized)
--   - Immutable is_guest_origin (guest-owned sessions MUST have is_guest_origin = true)
--   - Full 5-column composite FK to private.daily_challenges
--   - Composite FK to private.alien_dataset_revisions (no implicit dataset default)
--   - Lifecycle transitions (active -> won|lost|abandoned|expired only)
--   - Server-authoritative BIGINT elapsed_ms & timestamp ordering checks
--   - RLS enabled (deny-by-default) and all privileges revoked from PUBLIC/anon/authenticated

CREATE TABLE private.game_sessions (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  user_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  guest_session_id uuid REFERENCES private.guest_sessions (id) ON DELETE SET NULL,
  is_anonymized boolean NOT NULL DEFAULT false,
  is_guest_origin boolean NOT NULL DEFAULT false,
  collection_id bigint NOT NULL REFERENCES public.collections (id) ON DELETE RESTRICT,
  mode text NOT NULL,
  daily_challenge_id bigint,
  target_alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE RESTRICT,
  rule_version integer NOT NULL REFERENCES private.game_rule_versions (version) ON DELETE RESTRICT,
  dataset_version integer NOT NULL,
  status text NOT NULL DEFAULT 'active',
  guess_count smallint NOT NULL DEFAULT 0,
  started_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  last_activity_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  completed_at timestamptz,
  elapsed_ms bigint,
  CONSTRAINT game_sessions_dataset_target_fkey
    FOREIGN KEY (dataset_version, target_alien_id)
    REFERENCES private.alien_dataset_revisions (dataset_version, alien_id)
    ON DELETE RESTRICT,
  -- Full 5-column composite FK pinning daily challenge, collection, target, dataset, and rule.
  CONSTRAINT game_sessions_daily_challenge_fkey
    FOREIGN KEY (daily_challenge_id, collection_id, target_alien_id, dataset_version, rule_version)
    REFERENCES private.daily_challenges (id, collection_id, target_alien_id, dataset_version, rule_version)
    ON DELETE RESTRICT,
  CONSTRAINT game_sessions_ownership_three_state CHECK (
    (is_anonymized = false AND user_id IS NOT NULL AND guest_session_id IS NULL)
    OR (is_anonymized = false AND user_id IS NULL AND guest_session_id IS NOT NULL)
    OR (is_anonymized = true AND user_id IS NULL AND guest_session_id IS NULL)
  ),
  CONSTRAINT game_sessions_guest_requires_origin CHECK (
    guest_session_id IS NULL OR is_guest_origin = true
  ),
  CONSTRAINT game_sessions_mode_valid CHECK (mode IN ('daily', 'unlimited')),
  CONSTRAINT game_sessions_mode_daily_fk CHECK (
    (mode = 'daily') = (daily_challenge_id IS NOT NULL)
  ),
  CONSTRAINT game_sessions_status_valid CHECK (
    status IN ('active', 'won', 'lost', 'abandoned', 'expired')
  ),
  CONSTRAINT game_sessions_guess_count_range CHECK (guess_count BETWEEN 0 AND 50),
  CONSTRAINT game_sessions_completed_matches_status CHECK (
    (status = 'active') = (completed_at IS NULL)
  ),
  CONSTRAINT game_sessions_elapsed_ms_valid CHECK (
    elapsed_ms IS NULL OR elapsed_ms >= 0
  ),
  CONSTRAINT game_sessions_elapsed_matches_status CHECK (
    (status = 'active' AND elapsed_ms IS NULL)
    OR (status <> 'active' AND elapsed_ms IS NOT NULL)
  ),
  CONSTRAINT game_sessions_activity_after_start CHECK (last_activity_at >= started_at),
  CONSTRAINT game_sessions_completed_after_start CHECK (
    completed_at IS NULL OR completed_at >= started_at
  ),
  CONSTRAINT game_sessions_completed_after_activity CHECK (
    completed_at IS NULL OR completed_at >= last_activity_at
  )
);

-- One daily session per registered user per challenge (NULL-safe partial unique indexes).
CREATE UNIQUE INDEX game_sessions_user_daily_uidx
  ON private.game_sessions (user_id, daily_challenge_id)
  WHERE user_id IS NOT NULL AND mode = 'daily';

-- One daily session per guest identity per challenge.
CREATE UNIQUE INDEX game_sessions_guest_daily_uidx
  ON private.game_sessions (guest_session_id, daily_challenge_id)
  WHERE guest_session_id IS NOT NULL AND mode = 'daily';

-- Resume active session & recent player history.
CREATE INDEX game_sessions_user_status_started_idx
  ON private.game_sessions (user_id, status, started_at DESC)
  WHERE user_id IS NOT NULL;

CREATE INDEX game_sessions_guest_status_started_idx
  ON private.game_sessions (guest_session_id, status, started_at DESC)
  WHERE guest_session_id IS NOT NULL;

-- Unlimited session inactivity expiration scan (30-day policy).
CREATE INDEX game_sessions_active_inactivity_idx
  ON private.game_sessions (mode, last_activity_at)
  WHERE status = 'active';

-- Reverse daily_challenge lookup.
CREATE INDEX game_sessions_daily_challenge_idx
  ON private.game_sessions (daily_challenge_id)
  WHERE daily_challenge_id IS NOT NULL;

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
      -- Unlimited mode: validate collection membership against pinned immutable snapshot.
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

  -- 2. Ownership transition rules.
  IF OLD.is_anonymized = true AND NEW.is_anonymized = false THEN
    RAISE EXCEPTION 'Anonymization on game session % is irreversible', OLD.id
      USING ERRCODE = 'check_violation';
  END IF;

  IF OLD.user_id IS NOT NULL
    AND NEW.user_id IS NOT NULL
    AND NEW.user_id IS DISTINCT FROM OLD.user_id THEN
    RAISE EXCEPTION 'Cannot reassign game session % between different registered users', OLD.id
      USING ERRCODE = 'check_violation';
  END IF;

  -- 3. Lifecycle transition rules (one-way from active -> terminal).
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
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_game_session_lifecycle()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER game_sessions_validate_lifecycle
  BEFORE INSERT OR UPDATE ON private.game_sessions
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_game_session_lifecycle();

ALTER TABLE private.game_sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.game_sessions FROM PUBLIC, anon, authenticated;
