-- Phase 4C.3 — Migration B: Alien catalog, junctions, media & integrity triggers
--
-- Creates:
--   - public.aliens
--   - public.alien_collections
--   - public.alien_colors
--   - public.alien_abilities
--   - public.alien_media
--   - private.prevent_alien_base_cycle()
--   - private.prevent_combined_collection_membership()
--   - private.prevent_collection_combined_with_members()
--
-- Security:
--   - RLS enabled in the same migration on all five public tables.
--   - Explicit least-privilege SELECT-only grants for anon and authenticated.
--   - Column-level SELECT on public.aliens excludes private editorial `metadata`.
--   - Every new internal function explicitly revokes EXECUTE from PUBLIC, anon, authenticated.
--   - No alien dataset or media binaries are populated here.

-- ---------------------------------------------------------------------------
-- public.aliens
-- ---------------------------------------------------------------------------

CREATE TABLE public.aliens (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  display_name text NOT NULL,
  alt_names text[] NOT NULL DEFAULT '{}'::text[],
  species_id bigint REFERENCES public.species (id) ON DELETE RESTRICT,
  home_planet_id bigint REFERENCES public.planets (id) ON DELETE RESTRICT,
  first_appearance_collection_id bigint REFERENCES public.collections (id) ON DELETE RESTRICT,
  base_alien_id bigint REFERENCES public.aliens (id) ON DELETE RESTRICT,
  transformation_type text NOT NULL DEFAULT 'standard',
  height_cm numeric(6,2),
  height_max_cm numeric(6,2),
  height_status text NOT NULL DEFAULT 'unknown',
  arm_count smallint,
  can_fly boolean,
  description text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  eligibility_status text NOT NULL DEFAULT 'draft',
  dataset_version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT aliens_slug_unique UNIQUE (slug),
  CONSTRAINT aliens_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT aliens_display_name_valid CHECK (
    pg_catalog.btrim(display_name) <> ''
    AND display_name = pg_catalog.btrim(display_name)
    AND display_name ~ '[^[:space:]]'
    AND display_name !~ '^[[:space:]]'
    AND display_name !~ '[[:space:]]$'
    AND display_name !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT aliens_no_self_base CHECK (base_alien_id IS NULL OR base_alien_id <> id),
  CONSTRAINT aliens_transformation_type_valid CHECK (
    transformation_type IN ('standard', 'ultimate', 'fusion', 'variant')
  ),
  CONSTRAINT aliens_height_status_valid CHECK (
    height_status IN ('exact', 'variable', 'unknown')
  ),
  CONSTRAINT aliens_height_consistency CHECK (
    (
      height_status = 'exact'
      AND height_cm IS NOT NULL
      AND height_cm > 0
      AND height_max_cm IS NULL
    )
    OR (
      height_status = 'variable'
      AND height_cm IS NOT NULL
      AND height_cm > 0
      AND height_max_cm IS NOT NULL
      AND height_max_cm >= height_cm
    )
    OR (
      height_status = 'unknown'
      AND height_cm IS NULL
      AND height_max_cm IS NULL
    )
  ),
  CONSTRAINT aliens_arm_count_non_negative CHECK (arm_count IS NULL OR arm_count >= 0),
  CONSTRAINT aliens_metadata_is_object CHECK (pg_catalog.jsonb_typeof(metadata) = 'object'),
  CONSTRAINT aliens_eligibility_status_valid CHECK (
    eligibility_status IN ('draft', 'eligible', 'archived')
  ),
  CONSTRAINT aliens_dataset_version_positive CHECK (dataset_version >= 1)
);

CREATE INDEX aliens_eligibility_display_name_idx
  ON public.aliens (eligibility_status, display_name);

CREATE INDEX aliens_base_alien_id_idx
  ON public.aliens (base_alien_id)
  WHERE base_alien_id IS NOT NULL;

CREATE TRIGGER aliens_set_updated_at
  BEFORE UPDATE ON public.aliens
  FOR EACH ROW
  EXECUTE FUNCTION private.set_updated_at();

-- Prevent multi-hop and concurrent transformation variant cycles.
-- Uses a transaction-scoped advisory lock scoped to `public.aliens.base_alien_id`
-- so concurrent updates (e.g., A->B and B->A) serialize deterministically without deadlocks.
CREATE OR REPLACE FUNCTION private.prevent_alien_base_cycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_has_cycle boolean;
BEGIN
  IF NEW.base_alien_id IS NULL THEN
    RETURN NEW;
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('public.aliens.base_alien_id', 0)
  );

  IF NEW.id IS NOT NULL AND NEW.base_alien_id = NEW.id THEN
    RAISE EXCEPTION 'Alien % cannot reference itself as base_alien_id', NEW.id
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.id IS NULL THEN
    RETURN NEW;
  END IF;

  WITH RECURSIVE ancestors (alien_id, next_base_id) AS (
    SELECT a.id, a.base_alien_id
    FROM public.aliens AS a
    WHERE a.id = NEW.base_alien_id
    UNION
    SELECT parent.id, parent.base_alien_id
    FROM public.aliens AS parent
    INNER JOIN ancestors AS anc ON parent.id = anc.next_base_id
    WHERE anc.next_base_id IS NOT NULL
  )
  SELECT EXISTS (
    SELECT 1
    FROM ancestors
    WHERE alien_id = NEW.id
  )
  INTO v_has_cycle;

  IF v_has_cycle THEN
    RAISE EXCEPTION 'Transformation cycle detected involving alien % and base %',
      NEW.id,
      NEW.base_alien_id
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_alien_base_cycle() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER aliens_prevent_base_cycle
  BEFORE INSERT OR UPDATE OF base_alien_id ON public.aliens
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_alien_base_cycle();

ALTER TABLE public.aliens ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.aliens FROM PUBLIC, anon, authenticated;

-- Explicit column-level SELECT excludes private editorial `metadata`.
GRANT SELECT (
  id,
  slug,
  display_name,
  alt_names,
  species_id,
  home_planet_id,
  first_appearance_collection_id,
  base_alien_id,
  transformation_type,
  height_cm,
  height_max_cm,
  height_status,
  arm_count,
  can_fly,
  description,
  eligibility_status,
  dataset_version,
  created_at,
  updated_at
) ON TABLE public.aliens TO anon, authenticated;

CREATE POLICY aliens_select_eligible
  ON public.aliens
  FOR SELECT
  TO anon, authenticated
  USING (eligibility_status = 'eligible');

-- ---------------------------------------------------------------------------
-- public.alien_collections
-- ---------------------------------------------------------------------------

CREATE TABLE public.alien_collections (
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE CASCADE,
  collection_id bigint NOT NULL REFERENCES public.collections (id) ON DELETE CASCADE,
  appearance_notes text,
  PRIMARY KEY (alien_id, collection_id)
);

CREATE INDEX alien_collections_collection_alien_idx
  ON public.alien_collections (collection_id, alien_id);

-- Reject direct membership in combined collections (e.g., master-control).
-- Uses FOR SHARE on the target collection row to serialize with concurrent
-- UPDATE public.collections SET is_combined = true (which holds FOR UPDATE).
CREATE OR REPLACE FUNCTION private.prevent_combined_collection_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_is_combined boolean;
BEGIN
  SELECT c.is_combined
  INTO v_is_combined
  FROM public.collections AS c
  WHERE c.id = NEW.collection_id
  FOR SHARE;

  IF v_is_combined IS TRUE THEN
    RAISE EXCEPTION 'Cannot assign alien % directly to combined collection %',
      NEW.alien_id,
      NEW.collection_id
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_combined_collection_membership()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER alien_collections_prevent_combined
  BEFORE INSERT OR UPDATE OF collection_id ON public.alien_collections
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_combined_collection_membership();

-- Prevent marking a primary collection as combined while direct memberships exist.
CREATE OR REPLACE FUNCTION private.prevent_collection_combined_with_members()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW.is_combined = true AND OLD.is_combined = false THEN
    IF EXISTS (
      SELECT 1
      FROM public.alien_collections AS ac
      WHERE ac.collection_id = NEW.id
    ) THEN
      RAISE EXCEPTION 'Cannot mark collection % as combined while direct alien memberships exist',
        NEW.id
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.prevent_collection_combined_with_members()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER collections_prevent_combined_with_members
  BEFORE UPDATE OF is_combined ON public.collections
  FOR EACH ROW
  EXECUTE FUNCTION private.prevent_collection_combined_with_members();

ALTER TABLE public.alien_collections ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.alien_collections FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.alien_collections TO anon, authenticated;

CREATE POLICY alien_collections_select_eligible
  ON public.alien_collections
  FOR SELECT
  TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.aliens AS a
      WHERE a.id = alien_collections.alien_id
        AND a.eligibility_status = 'eligible'
    )
    AND EXISTS (
      SELECT 1
      FROM public.collections AS c
      WHERE c.id = alien_collections.collection_id
        AND c.is_available = true
    )
  );

-- ---------------------------------------------------------------------------
-- public.alien_colors
-- ---------------------------------------------------------------------------

CREATE TABLE public.alien_colors (
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE CASCADE,
  color_id bigint NOT NULL REFERENCES public.colors (id) ON DELETE RESTRICT,
  role text NOT NULL,
  PRIMARY KEY (alien_id, color_id),
  CONSTRAINT alien_colors_role_valid CHECK (role IN ('primary', 'secondary', 'accent'))
);

CREATE INDEX alien_colors_color_alien_idx
  ON public.alien_colors (color_id, alien_id);

ALTER TABLE public.alien_colors ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.alien_colors FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.alien_colors TO anon, authenticated;

CREATE POLICY alien_colors_select_eligible
  ON public.alien_colors
  FOR SELECT
  TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.aliens AS a
      WHERE a.id = alien_colors.alien_id
        AND a.eligibility_status = 'eligible'
    )
  );

-- ---------------------------------------------------------------------------
-- public.alien_abilities
-- ---------------------------------------------------------------------------

CREATE TABLE public.alien_abilities (
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE CASCADE,
  ability_id bigint NOT NULL REFERENCES public.abilities (id) ON DELETE RESTRICT,
  PRIMARY KEY (alien_id, ability_id)
);

CREATE INDEX alien_abilities_ability_alien_idx
  ON public.alien_abilities (ability_id, alien_id);

ALTER TABLE public.alien_abilities ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.alien_abilities FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.alien_abilities TO anon, authenticated;

CREATE POLICY alien_abilities_select_eligible
  ON public.alien_abilities
  FOR SELECT
  TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.aliens AS a
      WHERE a.id = alien_abilities.alien_id
        AND a.eligibility_status = 'eligible'
    )
  );

-- ---------------------------------------------------------------------------
-- public.alien_media
-- ---------------------------------------------------------------------------

CREATE TABLE public.alien_media (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  alien_id bigint NOT NULL REFERENCES public.aliens (id) ON DELETE CASCADE,
  collection_id bigint REFERENCES public.collections (id) ON DELETE SET NULL,
  media_type text NOT NULL,
  bucket text NOT NULL,
  object_path text NOT NULL,
  mime_type text NOT NULL,
  attribution text,
  is_spoiler_safe boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT alien_media_bucket_object_unique UNIQUE (bucket, object_path),
  CONSTRAINT alien_media_type_valid CHECK (
    media_type IN ('portrait', 'silhouette', 'transformation_audio')
  ),
  CONSTRAINT alien_media_bucket_valid CHECK (
    pg_catalog.btrim(bucket) <> ''
    AND bucket = pg_catalog.btrim(bucket)
    AND bucket !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT alien_media_object_path_valid CHECK (
    pg_catalog.btrim(object_path) <> ''
    AND object_path = pg_catalog.btrim(object_path)
    AND object_path !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT alien_media_mime_type_valid CHECK (
    pg_catalog.btrim(mime_type) <> ''
    AND mime_type = pg_catalog.btrim(mime_type)
    AND mime_type !~ E'[\\x01-\\x1F\\x7F]'
  )
);

CREATE INDEX alien_media_lookup_idx
  ON public.alien_media (alien_id, media_type, is_spoiler_safe);

ALTER TABLE public.alien_media ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.alien_media FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.alien_media TO anon, authenticated;

CREATE POLICY alien_media_select_safe_eligible
  ON public.alien_media
  FOR SELECT
  TO anon, authenticated
  USING (
    is_spoiler_safe = true
    AND EXISTS (
      SELECT 1
      FROM public.aliens AS a
      WHERE a.id = alien_media.alien_id
        AND a.eligibility_status = 'eligible'
    )
  );
