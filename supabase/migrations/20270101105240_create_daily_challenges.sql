-- Phase 4C.4 — Migration B: Daily challenge batches & immutable daily challenges
--
-- Creates inside the unexposed `private` schema:
--   - private.daily_challenge_batches (created BEFORE daily_challenges)
--   - private.daily_challenges (pins rule_version + dataset_version, immutable when published)
--
-- Security:
--   - `private` is not exposed via PostgREST or GraphQL.
--   - Explicit REVOKE ALL on tables, sequences, and internal helper functions from
--     PUBLIC, anon, and authenticated inside this migration transaction.
--   - RLS enabled with zero client policies (deny-by-default defense-in-depth).

-- ---------------------------------------------------------------------------
-- 1. private.daily_challenge_batches
-- ---------------------------------------------------------------------------

CREATE TABLE private.daily_challenge_batches (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  start_date_utc date NOT NULL,
  end_date_utc date NOT NULL,
  generated_count integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending',
  error_summary text,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT daily_challenge_batches_date_range CHECK (end_date_utc >= start_date_utc),
  CONSTRAINT daily_challenge_batches_generated_count_non_negative CHECK (generated_count >= 0),
  CONSTRAINT daily_challenge_batches_status_valid CHECK (
    status IN ('pending', 'completed', 'partial', 'failed')
  ),
  CONSTRAINT daily_challenge_batches_error_summary_clean CHECK (
    error_summary IS NULL OR error_summary !~ E'[\\x01-\\x1F\\x7F]'
  )
);

CREATE INDEX daily_challenge_batches_status_created_idx
  ON private.daily_challenge_batches (status, created_at DESC);

ALTER TABLE private.daily_challenge_batches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.daily_challenge_batches FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.daily_challenge_batches', 'id');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. private.daily_challenges
-- ---------------------------------------------------------------------------

CREATE TABLE private.daily_challenges (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  collection_id bigint NOT NULL REFERENCES public.collections (id) ON DELETE RESTRICT,
  challenge_date date NOT NULL,
  target_alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE RESTRICT,
  dataset_version integer NOT NULL,
  rule_version integer NOT NULL REFERENCES private.game_rule_versions (version) ON DELETE RESTRICT,
  batch_id bigint REFERENCES private.daily_challenge_batches (id) ON DELETE SET NULL,
  is_published boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT daily_challenges_dataset_target_fkey
    FOREIGN KEY (dataset_version, target_alien_id)
    REFERENCES private.alien_dataset_revisions (dataset_version, alien_id)
    ON DELETE RESTRICT,
  CONSTRAINT daily_challenges_collection_date_unique
    UNIQUE (collection_id, challenge_date),
  -- Retained for compatibility with documented composite FK.
  CONSTRAINT daily_challenges_id_coll_target_unique
    UNIQUE (id, collection_id, target_alien_id),
  -- Full candidate key for future private.game_sessions composite FK ensuring
  -- challenge, collection, target, dataset_version, and rule_version cannot diverge.
  CONSTRAINT daily_challenges_session_integrity_unique
    UNIQUE (id, collection_id, target_alien_id, dataset_version, rule_version)
);

CREATE INDEX daily_challenges_batch_id_idx
  ON private.daily_challenges (batch_id)
  WHERE batch_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.validate_daily_challenge_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_slug text;
  v_is_combined boolean;
  v_snap_collections jsonb;
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.is_published = true THEN
    IF NEW.id IS DISTINCT FROM OLD.id
      OR NEW.collection_id IS DISTINCT FROM OLD.collection_id
      OR NEW.challenge_date IS DISTINCT FROM OLD.challenge_date
      OR NEW.target_alien_id IS DISTINCT FROM OLD.target_alien_id
      OR NEW.dataset_version IS DISTINCT FROM OLD.dataset_version
      OR NEW.rule_version IS DISTINCT FROM OLD.rule_version
      OR NEW.created_at IS DISTINCT FROM OLD.created_at
      OR NEW.is_published IS DISTINCT FROM OLD.is_published THEN
      RAISE EXCEPTION
        'Published daily challenge % (collection %, date %) is immutable; only batch_id bookkeeping updates are permitted',
        OLD.id,
        OLD.collection_id,
        OLD.challenge_date
        USING ERRCODE = 'check_violation';
    END IF;
    -- Allow batch_id bookkeeping updates (including FK ON DELETE SET NULL).
    RETURN NEW;
  END IF;

  -- Validate target collection membership against the PINNED immutable snapshot
  -- (never mutable live public.alien_collections rows).
  SELECT c.slug, c.is_combined
  INTO v_slug, v_is_combined
  FROM public.collections AS c
  WHERE c.id = NEW.collection_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Collection % does not exist', NEW.collection_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  SELECT r.attribute_snapshot -> 'collections'
  INTO v_snap_collections
  FROM private.alien_dataset_revisions AS r
  WHERE r.dataset_version = NEW.dataset_version
    AND r.alien_id = NEW.target_alien_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Missing dataset revision (version %, alien %) for daily challenge',
      NEW.dataset_version,
      NEW.target_alien_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_is_combined THEN
    IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
      OR pg_catalog.jsonb_array_length(v_snap_collections) < 1 THEN
      RAISE EXCEPTION
        'Master Control challenge target % must belong to at least one primary collection in dataset_version %',
        NEW.target_alien_id,
        NEW.dataset_version
        USING ERRCODE = 'check_violation';
    END IF;
  ELSE
    IF pg_catalog.jsonb_typeof(v_snap_collections) <> 'array'
      OR NOT (v_snap_collections ? v_slug) THEN
      RAISE EXCEPTION
        'Target alien % does not belong to collection "%" in dataset_version %',
        NEW.target_alien_id,
        v_slug,
        NEW.dataset_version
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_daily_challenge_integrity()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER daily_challenges_validate_integrity
  BEFORE INSERT OR UPDATE ON private.daily_challenges
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_daily_challenge_integrity();

CREATE OR REPLACE FUNCTION private.prevent_published_daily_challenge_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF OLD.is_published = true THEN
    RAISE EXCEPTION
      'Published daily challenge % (collection %, date %) cannot be deleted',
      OLD.id,
      OLD.collection_id,
      OLD.challenge_date
      USING ERRCODE = 'restrict_violation';
  END IF;

  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_published_daily_challenge_delete()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER daily_challenges_prevent_published_delete
  BEFORE DELETE ON private.daily_challenges
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_published_daily_challenge_delete();

ALTER TABLE private.daily_challenges ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.daily_challenges FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.daily_challenges', 'id');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;
