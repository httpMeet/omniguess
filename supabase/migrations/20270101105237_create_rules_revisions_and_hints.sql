-- Phase 4C.4 — Migration A: Game rule versions, protected hints & dataset revisions
--
-- Creates inside the unexposed `private` schema:
--   - private.game_rule_versions (seeded with approved v1 configuration)
--   - private.alien_hints
--   - private.alien_dataset_revisions
--
-- Security:
--   - `private` is not exposed via PostgREST or GraphQL.
--   - Explicit REVOKE ALL on tables, sequences, and internal helper functions from
--     PUBLIC, anon, and authenticated inside this migration transaction.
--   - RLS enabled with zero client policies (deny-by-default defense-in-depth).

-- ---------------------------------------------------------------------------
-- Validation helpers (all IMMUTABLE, SECURITY INVOKER, empty search_path)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.is_valid_json_nonneg_int(p_val jsonb)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT p_val IS NOT NULL
    AND pg_catalog.jsonb_typeof(p_val) = 'number'
    AND (p_val #>> '{}') ~ '^(0|[1-9][0-9]*)$';
$$;

REVOKE ALL ON FUNCTION private.is_valid_json_nonneg_int(jsonb)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.is_valid_hint_thresholds(
  p_thresholds jsonb,
  p_max_guesses smallint
)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_keys text[] := ARRAY['small', 'detailed', 'silhouette', 'first_letter'];
  v_key text;
  v_val jsonb;
  v_int integer;
  v_prev integer := 0;
BEGIN
  IF p_thresholds IS NULL OR pg_catalog.jsonb_typeof(p_thresholds) <> 'object' THEN
    RETURN false;
  END IF;

  -- Require the exact set of 4 approved hint keys (no missing or unknown keys).
  IF (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.jsonb_object_keys(p_thresholds)
  ) <> 4 THEN
    RETURN false;
  END IF;

  FOREACH v_key IN ARRAY v_keys LOOP
    IF NOT (p_thresholds ? v_key) THEN
      RETURN false;
    END IF;

    v_val := p_thresholds -> v_key;
    IF pg_catalog.jsonb_typeof(v_val) = 'null' THEN
      -- Explicitly disabled hint type for future rule versions.
      CONTINUE;
    END IF;

    IF NOT private.is_valid_json_nonneg_int(v_val) THEN
      RETURN false;
    END IF;

    v_int := (v_val #>> '{}')::integer;
    IF v_int <= 0 OR v_int >= p_max_guesses THEN
      RETURN false;
    END IF;

    IF v_int <= v_prev THEN
      RETURN false;
    END IF;

    v_prev := v_int;
  END LOOP;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.is_valid_hint_thresholds(jsonb, smallint)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.is_valid_scoring_config(p_cfg jsonb)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_top_keys text[] := ARRAY[
    'starting_score',
    'incorrect_guess_penalty',
    'hint_penalties',
    'first_attempt_bonus',
    'loss_score',
    'minimum_score',
    'maximum_score'
  ];
  v_hint_keys text[] := ARRAY['small', 'detailed', 'silhouette', 'first_letter'];
  v_key text;
  v_hp jsonb;
  v_start integer;
  v_loss integer;
  v_min integer;
  v_max integer;
BEGIN
  IF p_cfg IS NULL OR pg_catalog.jsonb_typeof(p_cfg) <> 'object' THEN
    RETURN false;
  END IF;

  IF (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.jsonb_object_keys(p_cfg)
  ) <> 7 THEN
    RETURN false;
  END IF;

  FOREACH v_key IN ARRAY v_top_keys LOOP
    IF NOT (p_cfg ? v_key) THEN
      RETURN false;
    END IF;
    IF v_key <> 'hint_penalties' AND NOT private.is_valid_json_nonneg_int(p_cfg -> v_key) THEN
      RETURN false;
    END IF;
  END LOOP;

  v_hp := p_cfg -> 'hint_penalties';
  IF pg_catalog.jsonb_typeof(v_hp) <> 'object' THEN
    RETURN false;
  END IF;
  IF (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.jsonb_object_keys(v_hp)
  ) <> 4 THEN
    RETURN false;
  END IF;
  FOREACH v_key IN ARRAY v_hint_keys LOOP
    IF NOT (v_hp ? v_key) OR NOT private.is_valid_json_nonneg_int(v_hp -> v_key) THEN
      RETURN false;
    END IF;
  END LOOP;

  v_start := (p_cfg ->> 'starting_score')::integer;
  v_loss := (p_cfg ->> 'loss_score')::integer;
  v_min := (p_cfg ->> 'minimum_score')::integer;
  v_max := (p_cfg ->> 'maximum_score')::integer;

  IF v_min > v_max OR v_loss < v_min OR v_loss > v_max OR v_start < v_min OR v_start > v_max THEN
    RETURN false;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.is_valid_scoring_config(jsonb)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.is_valid_attribute_snapshot(p_snap jsonb)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_required_keys text[] := ARRAY[
    'slug',
    'display_name',
    'species',
    'home_planet',
    'colors',
    'height_status',
    'height_cm',
    'height_max_cm',
    'arm_count',
    'can_fly',
    'abilities',
    'transformation_type',
    'collections'
  ];
  v_key text;
  v_h_status text;
  v_h_cm numeric;
  v_h_max numeric;
  v_coll jsonb;
BEGIN
  IF p_snap IS NULL OR pg_catalog.jsonb_typeof(p_snap) <> 'object' THEN
    RETURN false;
  END IF;

  FOREACH v_key IN ARRAY v_required_keys LOOP
    IF NOT (p_snap ? v_key) THEN
      RETURN false;
    END IF;
  END LOOP;

  IF pg_catalog.jsonb_typeof(p_snap -> 'slug') <> 'string'
    OR pg_catalog.btrim(p_snap ->> 'slug') = ''
    OR (p_snap ->> 'slug') !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'display_name') <> 'string'
    OR pg_catalog.btrim(p_snap ->> 'display_name') = '' THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'species') NOT IN ('null', 'string', 'object') THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'home_planet') NOT IN ('null', 'string', 'object') THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'colors') <> 'array'
    OR pg_catalog.jsonb_typeof(p_snap -> 'abilities') <> 'array'
    OR pg_catalog.jsonb_typeof(p_snap -> 'collections') <> 'array' THEN
    RETURN false;
  END IF;

  -- Every collection entry must be a non-empty kebab-case slug string.
  FOR v_coll IN SELECT pg_catalog.jsonb_array_elements(p_snap -> 'collections') LOOP
    IF pg_catalog.jsonb_typeof(v_coll) <> 'string'
      OR (v_coll #>> '{}') !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
      RETURN false;
    END IF;
  END LOOP;

  IF pg_catalog.jsonb_typeof(p_snap -> 'transformation_type') <> 'string'
    OR (p_snap ->> 'transformation_type') NOT IN ('standard', 'ultimate', 'fusion', 'variant') THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'arm_count') <> 'null'
    AND NOT private.is_valid_json_nonneg_int(p_snap -> 'arm_count') THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'can_fly') NOT IN ('null', 'boolean') THEN
    RETURN false;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snap -> 'height_status') <> 'string' THEN
    RETURN false;
  END IF;

  v_h_status := p_snap ->> 'height_status';
  IF v_h_status = 'unknown' THEN
    IF pg_catalog.jsonb_typeof(p_snap -> 'height_cm') <> 'null'
      OR pg_catalog.jsonb_typeof(p_snap -> 'height_max_cm') <> 'null' THEN
      RETURN false;
    END IF;
  ELSIF v_h_status = 'exact' THEN
    IF pg_catalog.jsonb_typeof(p_snap -> 'height_cm') <> 'number'
      OR pg_catalog.jsonb_typeof(p_snap -> 'height_max_cm') <> 'null' THEN
      RETURN false;
    END IF;
    v_h_cm := (p_snap ->> 'height_cm')::numeric;
    IF v_h_cm = 'NaN'::numeric OR v_h_cm <= 0 THEN
      RETURN false;
    END IF;
  ELSIF v_h_status = 'variable' THEN
    IF pg_catalog.jsonb_typeof(p_snap -> 'height_cm') <> 'number'
      OR pg_catalog.jsonb_typeof(p_snap -> 'height_max_cm') <> 'number' THEN
      RETURN false;
    END IF;
    v_h_cm := (p_snap ->> 'height_cm')::numeric;
    v_h_max := (p_snap ->> 'height_max_cm')::numeric;
    IF v_h_cm = 'NaN'::numeric OR v_h_max = 'NaN'::numeric OR v_h_cm <= 0 OR v_h_max < v_h_cm THEN
      RETURN false;
    END IF;
  ELSE
    RETURN false;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.is_valid_attribute_snapshot(jsonb)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.is_valid_hints_snapshot(p_snap jsonb)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_key text;
  v_val jsonb;
  v_txt text;
BEGIN
  IF p_snap IS NULL OR pg_catalog.jsonb_typeof(p_snap) <> 'object' THEN
    RETURN false;
  END IF;

  FOR v_key, v_val IN SELECT * FROM pg_catalog.jsonb_each(p_snap) LOOP
    IF v_key NOT IN ('small', 'detailed', 'silhouette', 'first_letter') THEN
      RETURN false;
    END IF;

    IF pg_catalog.jsonb_typeof(v_val) = 'null' THEN
      CONTINUE;
    END IF;

    IF pg_catalog.jsonb_typeof(v_val) <> 'string' THEN
      RETURN false;
    END IF;

    v_txt := v_val #>> '{}';
    IF pg_catalog.btrim(v_txt) = ''
      OR v_txt <> pg_catalog.btrim(v_txt)
      OR v_txt ~ E'[\\x01-\\x1F\\x7F]' THEN
      RETURN false;
    END IF;

    IF v_key = 'first_letter' AND (pg_catalog.char_length(v_txt) <> 1 OR v_txt !~ '^[A-Za-z0-9]$') THEN
      RETURN false;
    END IF;

    IF v_key = 'silhouette' AND (
      v_txt ~ '^[a-zA-Z][a-zA-Z0-9+.-]*:'
      OR v_txt ~ '^/'
      OR v_txt ~ '/$'
      OR v_txt ~ '//'
      OR v_txt ~ '[?#\\]'
      OR v_txt ~ '(^|/)\.\.?(/|$)'
    ) THEN
      RETURN false;
    END IF;
  END LOOP;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.is_valid_hints_snapshot(jsonb)
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 1. private.game_rule_versions
-- ---------------------------------------------------------------------------

CREATE TABLE private.game_rule_versions (
  version integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  max_guesses smallint NOT NULL,
  hint_thresholds jsonb NOT NULL,
  scoring_config jsonb NOT NULL,
  is_active boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT game_rule_versions_max_guesses_range CHECK (max_guesses BETWEEN 1 AND 50),
  CONSTRAINT game_rule_versions_hint_thresholds_valid
    CHECK (private.is_valid_hint_thresholds(hint_thresholds, max_guesses)),
  CONSTRAINT game_rule_versions_scoring_config_valid
    CHECK (private.is_valid_scoring_config(scoring_config))
);

CREATE UNIQUE INDEX game_rule_versions_single_active_uidx
  ON private.game_rule_versions (is_active)
  WHERE is_active = true;

CREATE OR REPLACE FUNCTION private.prevent_rule_version_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Historical rule version % cannot be deleted', OLD.version
      USING ERRCODE = 'restrict_violation';
  END IF;

  IF NEW.version IS DISTINCT FROM OLD.version
    OR NEW.max_guesses IS DISTINCT FROM OLD.max_guesses
    OR NEW.hint_thresholds IS DISTINCT FROM OLD.hint_thresholds
    OR NEW.scoring_config IS DISTINCT FROM OLD.scoring_config
    OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'Rule version % configuration is immutable; only is_active may change',
      OLD.version
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_rule_version_mutation()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER game_rule_versions_immutable
  BEFORE UPDATE OR DELETE ON private.game_rule_versions
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_rule_version_mutation();

ALTER TABLE private.game_rule_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.game_rule_versions FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.game_rule_versions', 'version');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;

-- Seed approved initial active rule version (D2 & D3).
INSERT INTO private.game_rule_versions (
  max_guesses,
  hint_thresholds,
  scoring_config,
  is_active
)
SELECT
  10,
  '{
    "small": 3,
    "detailed": 5,
    "silhouette": 7,
    "first_letter": 9
  }'::jsonb,
  '{
    "starting_score": 1000,
    "incorrect_guess_penalty": 70,
    "hint_penalties": {
      "small": 50,
      "detailed": 75,
      "silhouette": 100,
      "first_letter": 125
    },
    "first_attempt_bonus": 250,
    "loss_score": 0,
    "minimum_score": 0,
    "maximum_score": 1250
  }'::jsonb,
  true
WHERE NOT EXISTS (SELECT 1 FROM private.game_rule_versions);

-- ---------------------------------------------------------------------------
-- 2. private.alien_hints
-- ---------------------------------------------------------------------------

CREATE TABLE private.alien_hints (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE CASCADE,
  hint_type text NOT NULL,
  content text NOT NULL,
  is_enabled boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT alien_hints_alien_type_unique UNIQUE (alien_id, hint_type),
  CONSTRAINT alien_hints_type_valid CHECK (
    hint_type IN ('small', 'detailed', 'silhouette', 'first_letter')
  ),
  CONSTRAINT alien_hints_content_valid CHECK (
    pg_catalog.btrim(content) <> ''
    AND content = pg_catalog.btrim(content)
    AND content ~ '[^[:space:]]'
    AND content !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT alien_hints_first_letter_format CHECK (
    hint_type <> 'first_letter'
    OR (pg_catalog.char_length(content) = 1 AND content ~ '^[A-Za-z0-9]$')
  ),
  CONSTRAINT alien_hints_silhouette_path_format CHECK (
    hint_type <> 'silhouette'
    OR (
      content !~ '^[a-zA-Z][a-zA-Z0-9+.-]*:'
      AND content !~ '^/'
      AND content !~ '/$'
      AND content !~ '//'
      AND content !~ '[?#\\]'
      AND content !~ '(^|/)\.\.?(/|$)'
    )
  )
);

ALTER TABLE private.alien_hints ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.alien_hints FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_seq text := pg_catalog.pg_get_serial_sequence('private.alien_hints', 'id');
BEGIN
  IF v_seq IS NOT NULL THEN
    EXECUTE pg_catalog.format('REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated', v_seq);
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. private.alien_dataset_revisions (immutable historical snapshots)
-- ---------------------------------------------------------------------------

CREATE TABLE private.alien_dataset_revisions (
  dataset_version integer NOT NULL,
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE RESTRICT,
  attribute_snapshot jsonb NOT NULL,
  hints_snapshot jsonb NOT NULL,
  published_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (dataset_version, alien_id),
  CONSTRAINT alien_dataset_revisions_version_positive CHECK (dataset_version >= 1),
  CONSTRAINT alien_dataset_revisions_attribute_snapshot_valid
    CHECK (private.is_valid_attribute_snapshot(attribute_snapshot)),
  CONSTRAINT alien_dataset_revisions_hints_snapshot_valid
    CHECK (private.is_valid_hints_snapshot(hints_snapshot))
);

CREATE INDEX alien_dataset_revisions_alien_id_idx
  ON private.alien_dataset_revisions (alien_id, dataset_version);

CREATE OR REPLACE FUNCTION private.prevent_dataset_revision_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Dataset revision (version %, alien %) is immutable and cannot be %d',
    OLD.dataset_version,
    OLD.alien_id,
    pg_catalog.lower(TG_OP)
    USING ERRCODE = 'restrict_violation';
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_dataset_revision_mutation()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER alien_dataset_revisions_immutable
  BEFORE UPDATE OR DELETE ON private.alien_dataset_revisions
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_dataset_revision_mutation();

ALTER TABLE private.alien_dataset_revisions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.alien_dataset_revisions FROM PUBLIC, anon, authenticated;
