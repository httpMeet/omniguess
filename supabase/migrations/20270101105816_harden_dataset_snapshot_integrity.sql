-- Phase 4C.4.1 — Immutable Dataset Snapshot & Collection Membership Hardening
--
-- Notes:
-- - Forward-only migration; does NOT modify previously applied migrations.
-- - Strengthens private.is_valid_attribute_snapshot() to enforce the exact canonical JSON
--   contract (13 exact keys, slug strings for species/home_planet, {slug, role} color objects,
--   unique slugs across colors/abilities/collections, NUMERIC(6,2) & SMALLINT range safety).
-- - Adds private.validate_dataset_revision_publication() BEFORE INSERT trigger to validate
--   alien eligibility, slug identity, and exact FULL-SET primary collection membership against
--   locked live catalog rows at publication time (never inside an IMMUTABLE JSON validator).
-- - Tightens Master Control check inside private.validate_daily_challenge_integrity() without
--   depending on mutable live public.alien_collections rows.
-- - Explicitly revalidates CHECK constraint on private.alien_dataset_revisions.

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
  v_val jsonb;
  v_txt text;
  v_elem jsonb;
  v_color_slug text;
  v_color_role text;
  v_seen_colors text[] := '{}'::text[];
  v_seen_abilities text[] := '{}'::text[];
  v_seen_collections text[] := '{}'::text[];
  v_h_status text;
  v_h_cm_txt text;
  v_h_max_txt text;
  v_h_cm numeric(6,2);
  v_h_max numeric(6,2);
  v_arms integer;
BEGIN
  IF p_snap IS NULL OR pg_catalog.jsonb_typeof(p_snap) <> 'object' THEN
    RETURN false;
  END IF;

  -- Require the exact 13 approved keys (no missing or unsupported keys).
  IF (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.jsonb_object_keys(p_snap)
  ) <> 13 THEN
    RETURN false;
  END IF;

  FOREACH v_key IN ARRAY v_required_keys LOOP
    IF NOT (p_snap ? v_key) THEN
      RETURN false;
    END IF;
  END LOOP;

  -- slug: normalized kebab-case string
  v_val := p_snap -> 'slug';
  IF pg_catalog.jsonb_typeof(v_val) <> 'string' THEN
    RETURN false;
  END IF;
  v_txt := v_val #>> '{}';
  IF v_txt !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
    RETURN false;
  END IF;

  -- display_name: non-blank, trimmed, no edge whitespace or control characters
  v_val := p_snap -> 'display_name';
  IF pg_catalog.jsonb_typeof(v_val) <> 'string' THEN
    RETURN false;
  END IF;
  v_txt := v_val #>> '{}';
  IF pg_catalog.btrim(v_txt) = ''
    OR v_txt <> pg_catalog.btrim(v_txt)
    OR v_txt !~ '[^[:space:]]'
    OR v_txt ~ '^[[:space:]]'
    OR v_txt ~ '[[:space:]]$'
    OR v_txt ~ E'[\\x01-\\x1F\\x7F]' THEN
    RETURN false;
  END IF;

  -- species & home_planet: valid kebab-case slug string OR JSON null
  FOREACH v_key IN ARRAY ARRAY['species', 'home_planet'] LOOP
    v_val := p_snap -> v_key;
    IF pg_catalog.jsonb_typeof(v_val) = 'null' THEN
      CONTINUE;
    END IF;
    IF pg_catalog.jsonb_typeof(v_val) <> 'string' THEN
      RETURN false;
    END IF;
    v_txt := v_val #>> '{}';
    IF v_txt !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
      RETURN false;
    END IF;
  END LOOP;

  -- colors: array of unique { "slug": "<kebab>", "role": "primary|secondary|accent" }
  v_val := p_snap -> 'colors';
  IF pg_catalog.jsonb_typeof(v_val) <> 'array' THEN
    RETURN false;
  END IF;
  FOR v_elem IN SELECT pg_catalog.jsonb_array_elements(v_val) LOOP
    IF pg_catalog.jsonb_typeof(v_elem) <> 'object' THEN
      RETURN false;
    END IF;
    IF (
      SELECT pg_catalog.count(*)
      FROM pg_catalog.jsonb_object_keys(v_elem)
    ) <> 2 THEN
      RETURN false;
    END IF;
    IF NOT (v_elem ? 'slug') OR NOT (v_elem ? 'role') THEN
      RETURN false;
    END IF;
    IF pg_catalog.jsonb_typeof(v_elem -> 'slug') <> 'string'
      OR pg_catalog.jsonb_typeof(v_elem -> 'role') <> 'string' THEN
      RETURN false;
    END IF;
    v_color_slug := v_elem ->> 'slug';
    v_color_role := v_elem ->> 'role';
    IF v_color_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
      RETURN false;
    END IF;
    IF v_color_role NOT IN ('primary', 'secondary', 'accent') THEN
      RETURN false;
    END IF;
    IF v_color_slug = ANY (v_seen_colors) THEN
      RETURN false;
    END IF;
    v_seen_colors := pg_catalog.array_append(v_seen_colors, v_color_slug);
  END LOOP;

  -- abilities: array of unique kebab-case slug strings
  v_val := p_snap -> 'abilities';
  IF pg_catalog.jsonb_typeof(v_val) <> 'array' THEN
    RETURN false;
  END IF;
  FOR v_elem IN SELECT pg_catalog.jsonb_array_elements(v_val) LOOP
    IF pg_catalog.jsonb_typeof(v_elem) <> 'string' THEN
      RETURN false;
    END IF;
    v_txt := v_elem #>> '{}';
    IF v_txt !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
      RETURN false;
    END IF;
    IF v_txt = ANY (v_seen_abilities) THEN
      RETURN false;
    END IF;
    v_seen_abilities := pg_catalog.array_append(v_seen_abilities, v_txt);
  END LOOP;

  -- collections: array of unique kebab-case slug strings (semantic check in publication trigger)
  v_val := p_snap -> 'collections';
  IF pg_catalog.jsonb_typeof(v_val) <> 'array' THEN
    RETURN false;
  END IF;
  FOR v_elem IN SELECT pg_catalog.jsonb_array_elements(v_val) LOOP
    IF pg_catalog.jsonb_typeof(v_elem) <> 'string' THEN
      RETURN false;
    END IF;
    v_txt := v_elem #>> '{}';
    IF v_txt !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' THEN
      RETURN false;
    END IF;
    IF v_txt = ANY (v_seen_collections) THEN
      RETURN false;
    END IF;
    v_seen_collections := pg_catalog.array_append(v_seen_collections, v_txt);
  END LOOP;

  -- transformation_type
  v_val := p_snap -> 'transformation_type';
  IF pg_catalog.jsonb_typeof(v_val) <> 'string'
    OR (v_val #>> '{}') NOT IN ('standard', 'ultimate', 'fusion', 'variant') THEN
    RETURN false;
  END IF;

  -- arm_count: null OR nonnegative SMALLINT (0..32767)
  v_val := p_snap -> 'arm_count';
  IF pg_catalog.jsonb_typeof(v_val) <> 'null' THEN
    IF NOT private.is_valid_json_nonneg_int(v_val) THEN
      RETURN false;
    END IF;
    IF pg_catalog.char_length(v_val #>> '{}') > 5 THEN
      RETURN false;
    END IF;
    v_arms := (v_val #>> '{}')::integer;
    IF v_arms > 32767 THEN
      RETURN false;
    END IF;
  END IF;

  -- can_fly: null OR boolean
  IF pg_catalog.jsonb_typeof(p_snap -> 'can_fly') NOT IN ('null', 'boolean') THEN
    RETURN false;
  END IF;

  -- height: exact | variable | unknown, NUMERIC(6,2) safe range (max 9999.99)
  v_val := p_snap -> 'height_status';
  IF pg_catalog.jsonb_typeof(v_val) <> 'string' THEN
    RETURN false;
  END IF;
  v_h_status := v_val #>> '{}';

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
    v_h_cm_txt := p_snap ->> 'height_cm';
    IF v_h_cm_txt !~ '^(0|[1-9][0-9]{0,3})(\.[0-9]{1,2})?$' THEN
      RETURN false;
    END IF;
    v_h_cm := v_h_cm_txt::numeric(6,2);
    IF v_h_cm <= 0 THEN
      RETURN false;
    END IF;
  ELSIF v_h_status = 'variable' THEN
    IF pg_catalog.jsonb_typeof(p_snap -> 'height_cm') <> 'number'
      OR pg_catalog.jsonb_typeof(p_snap -> 'height_max_cm') <> 'number' THEN
      RETURN false;
    END IF;
    v_h_cm_txt := p_snap ->> 'height_cm';
    v_h_max_txt := p_snap ->> 'height_max_cm';
    IF v_h_cm_txt !~ '^(0|[1-9][0-9]{0,3})(\.[0-9]{1,2})?$'
      OR v_h_max_txt !~ '^(0|[1-9][0-9]{0,3})(\.[0-9]{1,2})?$' THEN
      RETURN false;
    END IF;
    v_h_cm := v_h_cm_txt::numeric(6,2);
    v_h_max := v_h_max_txt::numeric(6,2);
    IF v_h_cm <= 0 OR v_h_max < v_h_cm THEN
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

-- Revalidate CHECK constraint explicitly against any existing rows.
ALTER TABLE private.alien_dataset_revisions
  DROP CONSTRAINT alien_dataset_revisions_attribute_snapshot_valid,
  ADD CONSTRAINT alien_dataset_revisions_attribute_snapshot_valid
    CHECK (private.is_valid_attribute_snapshot(attribute_snapshot));

-- Validate alien identity, eligibility, and FULL-SET primary collection membership
-- at immutable dataset revision publication time.
CREATE OR REPLACE FUNCTION private.validate_dataset_revision_publication()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_alien_slug text;
  v_eligibility text;
  v_snap_slug text;
  v_snap_collections text[];
  v_live_collections text[];
  v_bad_slug text;
BEGIN
  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Dataset revision publication requires READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

  -- Lock the alien row to serialize against eligibility/slug edits during publication.
  SELECT a.slug, a.eligibility_status
  INTO v_alien_slug, v_eligibility
  FROM public.aliens AS a
  WHERE a.id = NEW.alien_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Referenced alien % does not exist', NEW.alien_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_eligibility <> 'eligible' THEN
    RAISE EXCEPTION
      'Cannot publish dataset revision for alien % with eligibility_status "%"',
      NEW.alien_id,
      v_eligibility
      USING ERRCODE = 'check_violation';
  END IF;

  v_snap_slug := NEW.attribute_snapshot ->> 'slug';
  IF v_snap_slug IS DISTINCT FROM v_alien_slug THEN
    RAISE EXCEPTION
      'Dataset revision slug "%" does not match alien % slug "%"',
      v_snap_slug,
      NEW.alien_id,
      v_alien_slug
      USING ERRCODE = 'check_violation';
  END IF;

  -- Lock the alien's live collection memberships for the duration of this transaction.
  PERFORM 1
  FROM public.alien_collections AS ac
  WHERE ac.alien_id = NEW.alien_id
  FOR SHARE;

  SELECT COALESCE(
    pg_catalog.array_agg(elem ORDER BY elem),
    '{}'::text[]
  )
  INTO v_snap_collections
  FROM pg_catalog.jsonb_array_elements_text(NEW.attribute_snapshot -> 'collections') AS elem;

  -- Reject any nonexistent or combined collection slug explicitly.
  SELECT s.slug
  INTO v_bad_slug
  FROM pg_catalog.unnest(v_snap_collections) AS s(slug)
  LEFT JOIN public.collections AS c ON c.slug = s.slug
  WHERE c.id IS NULL OR c.is_combined = true
  LIMIT 1;

  IF FOUND THEN
    RAISE EXCEPTION
      'Dataset revision collection "%" is nonexistent or combined (primary collections only)',
      v_bad_slug
      USING ERRCODE = 'check_violation';
  END IF;

  -- Require exact FULL-SET match against live primary memberships at publication time.
  SELECT COALESCE(
    pg_catalog.array_agg(c.slug ORDER BY c.slug),
    '{}'::text[]
  )
  INTO v_live_collections
  FROM public.alien_collections AS ac
  INNER JOIN public.collections AS c ON c.id = ac.collection_id
  WHERE ac.alien_id = NEW.alien_id
    AND c.is_combined = false;

  IF v_snap_collections IS DISTINCT FROM v_live_collections THEN
    RAISE EXCEPTION
      'Dataset revision collections % do not match alien % live primary memberships %',
      v_snap_collections,
      NEW.alien_id,
      v_live_collections
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_dataset_revision_publication()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER alien_dataset_revisions_validate_publication
  BEFORE INSERT ON private.alien_dataset_revisions
  FOR EACH ROW
  EXECUTE FUNCTION private.validate_dataset_revision_publication();

-- Strengthen Master Control validation inside daily challenge trigger:
-- Reject empty arrays and ensure the combined collection slug itself is never treated
-- as a qualifying membership (all validation stays anchored to the pinned snapshot).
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
    RETURN NEW;
  END IF;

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
      OR pg_catalog.jsonb_array_length(v_snap_collections) < 1
      OR (v_snap_collections ? v_slug) THEN
      RAISE EXCEPTION
        'Master Control challenge target % must belong to at least one validated primary collection in dataset_version %',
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
