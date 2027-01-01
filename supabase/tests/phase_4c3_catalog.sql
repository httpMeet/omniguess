\set ON_ERROR_STOP on

-- Phase 4C.3 / 4C.3.1 — Catalog Integrity, Media Security & RLS Regression Tests
--
-- Runs entirely inside a single BEGIN; ... ROLLBACK; transaction using isolated
-- fixtures with unique slugs so no pre-existing records are ever modified or deleted.
-- Verifies exact SQLSTATEs and constraint names where applicable to avoid false positives.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Required tables, RLS status, and required seeded collections
--    (Future-proof: verifies named tables individually rather than fixed counts)
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tbl text;
  v_public_tables text[] := ARRAY[
    'public.profiles',
    'public.collections',
    'public.species',
    'public.planets',
    'public.colors',
    'public.abilities',
    'public.aliens',
    'public.alien_collections',
    'public.alien_colors',
    'public.alien_abilities',
    'public.alien_media'
  ];
  v_rls_enabled boolean;
BEGIN
  IF pg_catalog.to_regclass('private.guest_sessions') IS NULL THEN
    RAISE EXCEPTION 'Required table private.guest_sessions is missing';
  END IF;

  FOREACH v_tbl IN ARRAY v_public_tables LOOP
    IF pg_catalog.to_regclass(v_tbl) IS NULL THEN
      RAISE EXCEPTION 'Required table % is missing', v_tbl;
    END IF;

    SELECT c.relrowsecurity
    INTO v_rls_enabled
    FROM pg_catalog.pg_class AS c
    WHERE c.oid = pg_catalog.to_regclass(v_tbl);

    IF v_rls_enabled IS NOT TRUE THEN
      RAISE EXCEPTION 'RLS is not enabled on required exposed table %', v_tbl;
    END IF;
  END LOOP;

  IF NOT EXISTS (
    SELECT 1 FROM public.collections
    WHERE slug = 'classic' AND release_year = 2005 AND is_combined = false AND display_order = 1
  ) OR NOT EXISTS (
    SELECT 1 FROM public.collections
    WHERE slug = 'alien-force' AND release_year = 2008 AND is_combined = false AND display_order = 2
  ) OR NOT EXISTS (
    SELECT 1 FROM public.collections
    WHERE slug = 'ultimate-alien' AND release_year = 2010 AND is_combined = false AND display_order = 3
  ) OR NOT EXISTS (
    SELECT 1 FROM public.collections
    WHERE slug = 'omniverse' AND release_year = 2012 AND is_combined = false AND display_order = 4
  ) OR NOT EXISTS (
    SELECT 1 FROM public.collections
    WHERE slug = 'master-control' AND release_year IS NULL AND is_combined = true AND display_order = 5
  ) THEN
    RAISE EXCEPTION 'Required seeded collections metadata does not match approved specification';
  END IF;

  RAISE NOTICE 'PASS: All 12 required tables present, RLS enabled on all 11 exposed tables, and 5 required collections verified';
END;
$$;

-- Idempotent re-seed must not change collection count.
DO $$
DECLARE
  v_before integer;
  v_after integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_before FROM public.collections;
  INSERT INTO public.collections (
    slug, name, description, theme_id, release_year, artwork_path, display_order, is_combined, is_available
  )
  VALUES (
    'classic', 'Classic', 'Go back to where the adventure began.', 'classic', 2005,
    '/images/collections/classic.webp', 1, false, true
  )
  ON CONFLICT (slug) DO NOTHING;
  SELECT pg_catalog.count(*) INTO v_after FROM public.collections;
  IF v_before <> v_after THEN
    RAISE EXCEPTION 'Idempotent re-seed changed collection count from % to %', v_before, v_after;
  END IF;
  RAISE NOTICE 'PASS: Idempotent collection re-seed verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Function & table privilege hardening
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_fn text;
  v_tbl text;
  v_role text;
  v_fns text[] := ARRAY[
    'private.set_updated_at()',
    'private.prevent_alien_base_cycle()',
    'private.prevent_combined_collection_membership()',
    'private.prevent_collection_combined_with_members()'
  ];
  v_tbls text[] := ARRAY[
    'public.collections',
    'public.species',
    'public.planets',
    'public.colors',
    'public.abilities',
    'public.aliens',
    'public.alien_collections',
    'public.alien_colors',
    'public.alien_abilities',
    'public.alien_media'
  ];
BEGIN
  FOREACH v_fn IN ARRAY v_fns LOOP
    IF pg_catalog.has_function_privilege('anon', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('authenticated', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('public', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Unexpected EXECUTE privilege granted on %', v_fn;
    END IF;
  END LOOP;

  FOREACH v_tbl IN ARRAY v_tbls LOOP
    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
      IF pg_catalog.has_table_privilege(v_role, v_tbl, 'INSERT')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'UPDATE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'DELETE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'TRUNCATE') THEN
        RAISE EXCEPTION 'Unexpected write privilege for % on %', v_role, v_tbl;
      END IF;
    END LOOP;
  END LOOP;

  IF pg_catalog.has_column_privilege('anon', 'public.aliens', 'metadata', 'SELECT')
    OR pg_catalog.has_column_privilege('authenticated', 'public.aliens', 'metadata', 'SELECT') THEN
    RAISE EXCEPTION 'Unexpected SELECT privilege on public.aliens.metadata';
  END IF;

  RAISE NOTICE 'PASS: Function EXECUTE revocations, write privilege revocations, and metadata exclusion verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Reference table & collection constraints
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_con text;
BEGIN
  BEGIN
    INSERT INTO public.collections (slug, name, description, theme_id, release_year, display_order, is_combined)
    VALUES ('t4c31-combined-year', 'Test', 'Desc', 'classic', 2020, 9991, true);
    RAISE EXCEPTION 'Expected combined collection with release_year to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'collections_release_year_consistency' THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: combined collection with release_year rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.collections (slug, name, description, theme_id, release_year, display_order, is_combined)
    VALUES ('t4c31-primary-no-year', 'Test', 'Desc', 'classic', NULL, 9992, false);
    RAISE EXCEPTION 'Expected non-combined collection without release_year to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'collections_release_year_consistency' THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: non-combined collection without release_year rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.colors (slug, name, hex) VALUES ('t4c31-bad-color', 'T4C31 Bad Color', 'green');
    RAISE EXCEPTION 'Expected invalid hex color to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'colors_hex_valid' THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: invalid color hex rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.species (slug, name) VALUES ('Bad_Slug', 'T4C31 Bad Species');
    RAISE EXCEPTION 'Expected invalid slug to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'species_slug_kebab' THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: invalid kebab-case slug rejected (%)', v_con;
  END;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Alien, height (incl. NaN), FK, cycle, junction, and media constraints
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE _t4c31_ids (
  key text PRIMARY KEY,
  id bigint NOT NULL
) ON COMMIT DROP;

DO $$
DECLARE
  v_classic_id bigint;
  v_af_id bigint;
  v_master_id bigint;
  v_hidden_coll_id bigint;
  v_species_id bigint;
  v_planet_id bigint;
  v_color_id bigint;
  v_ability_id bigint;
  v_a bigint;
  v_b bigint;
  v_c bigint;
  v_draft bigint;
  v_archived bigint;
  v_safe_media bigint;
  v_old_updated_at timestamptz;
  v_new_updated_at timestamptz;
  v_con text;
  v_master_distinct integer;
BEGIN
  SELECT id INTO v_classic_id FROM public.collections WHERE slug = 'classic';
  SELECT id INTO v_af_id FROM public.collections WHERE slug = 'alien-force';
  SELECT id INTO v_master_id FROM public.collections WHERE slug = 'master-control';

  -- Isolated reference fixtures
  INSERT INTO public.species (slug, name) VALUES ('t4c31-species', 'T4C31 Species') RETURNING id INTO v_species_id;
  INSERT INTO public.planets (slug, name) VALUES ('t4c31-planet', 'T4C31 Planet') RETURNING id INTO v_planet_id;
  INSERT INTO public.colors (slug, name, hex) VALUES ('t4c31-green', 'T4C31 Green', '#00FF88') RETURNING id INTO v_color_id;
  INSERT INTO public.abilities (slug, name, category) VALUES ('t4c31-flight', 'T4C31 Flight', 'Mobility') RETURNING id INTO v_ability_id;

  INSERT INTO public.collections (
    slug, name, description, theme_id, release_year, display_order, is_combined, is_available
  )
  VALUES ('t4c31-hidden-coll', 'T4C31 Hidden', 'Unavailable test collection', 'classic', 2025, 9993, false, false)
  RETURNING id INTO v_hidden_coll_id;

  -- Height consistency failures (including NaN and missing min/max for variable)
  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-nan', 'NaN Height', 'exact', 'NaN'::numeric, NULL);
    RAISE EXCEPTION 'Expected NaN height_cm to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_cm_not_nan' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: NaN height_cm rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-max-nan', 'NaN Max Height', 'variable', 180.00, 'NaN'::numeric);
    RAISE EXCEPTION 'Expected NaN height_max_cm to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_max_cm_not_nan' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: NaN height_max_cm rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-exact-null', 'Exact Null', 'exact', NULL, NULL);
    RAISE EXCEPTION 'Expected exact NULL height to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: exact height with NULL rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-exact-max', 'Exact Max', 'exact', 180.00, 200.00);
    RAISE EXCEPTION 'Expected exact height with max to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: exact height with height_max_cm rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-var-nomin', 'Var No Min', 'variable', NULL, 200.00);
    RAISE EXCEPTION 'Expected variable height with missing min to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: variable height with missing minimum rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-var-nomax', 'Var No Max', 'variable', 180.00, NULL);
    RAISE EXCEPTION 'Expected variable height with missing max to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: variable height with missing maximum rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-var-inv', 'Var Inv', 'variable', 200.00, 150.00);
    RAISE EXCEPTION 'Expected variable height max < min to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: variable height max < min rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, height_status, height_cm, height_max_cm)
    VALUES ('t4c31-h-unk-num', 'Unk Num', 'unknown', 150.00, NULL);
    RAISE EXCEPTION 'Expected unknown height with numeric value to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_height_consistency' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: unknown height with numeric value rejected (%)', v_con;
  END;

  -- Alien enum, dataset_version, metadata, and FK failures
  BEGIN
    INSERT INTO public.aliens (slug, display_name, species_id)
    VALUES ('t4c31-bad-species-fk', 'Bad Species FK', -999999);
    RAISE EXCEPTION 'Expected invalid species FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_species_id_fkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid species_id FK rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, home_planet_id)
    VALUES ('t4c31-bad-planet-fk', 'Bad Planet FK', -999999);
    RAISE EXCEPTION 'Expected invalid planet FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_home_planet_id_fkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid home_planet_id FK rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, first_appearance_collection_id)
    VALUES ('t4c31-bad-coll-fk', 'Bad Coll FK', -999999);
    RAISE EXCEPTION 'Expected invalid first_appearance_collection_id FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_first_appearance_collection_id_fkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid first_appearance_collection_id FK rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, transformation_type)
    VALUES ('t4c31-bad-tx', 'Bad TX', 'omega');
    RAISE EXCEPTION 'Expected invalid transformation_type to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_transformation_type_valid' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid transformation_type rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, eligibility_status)
    VALUES ('t4c31-bad-elig', 'Bad Elig', 'published');
    RAISE EXCEPTION 'Expected invalid eligibility_status to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_eligibility_status_valid' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid eligibility_status rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, dataset_version)
    VALUES ('t4c31-bad-ver', 'Bad Ver', 0);
    RAISE EXCEPTION 'Expected invalid dataset_version to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_dataset_version_positive' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid dataset_version rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.aliens (slug, display_name, metadata)
    VALUES ('t4c31-meta-arr', 'Meta Arr', '[]'::jsonb);
    RAISE EXCEPTION 'Expected non-object metadata to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_metadata_is_object' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: non-object metadata rejected (%)', v_con;
  END;

  -- Valid alien fixtures: exact, variable, unknown, draft, archived
  INSERT INTO public.aliens (
    slug, display_name, species_id, home_planet_id, first_appearance_collection_id,
    height_status, height_cm, height_max_cm, arm_count, can_fly, metadata, eligibility_status
  )
  VALUES (
    't4c31-a', 'T4C31 A', v_species_id, v_planet_id, v_classic_id,
    'exact', 180.00, NULL, 2, true, '{"editorial_note":"secret"}'::jsonb, 'eligible'
  )
  RETURNING id INTO v_a;

  -- Duplicate slug check
  BEGIN
    INSERT INTO public.aliens (slug, display_name) VALUES ('t4c31-a', 'Duplicate A');
    RAISE EXCEPTION 'Expected duplicate alien slug to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'aliens_slug_unique' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: duplicate alien slug rejected (%)', v_con;
  END;

  INSERT INTO public.aliens (
    slug, display_name, base_alien_id, transformation_type,
    height_status, height_cm, height_max_cm, eligibility_status
  )
  VALUES ('t4c31-b', 'T4C31 B', v_a, 'ultimate', 'variable', 180.00, 250.00, 'eligible')
  RETURNING id INTO v_b;

  INSERT INTO public.aliens (
    slug, display_name, base_alien_id, transformation_type,
    height_status, eligibility_status
  )
  VALUES ('t4c31-c', 'T4C31 C', v_b, 'variant', 'unknown', 'eligible')
  RETURNING id INTO v_c;

  INSERT INTO public.aliens (slug, display_name, eligibility_status)
  VALUES ('t4c31-draft', 'T4C31 Draft', 'draft')
  RETURNING id INTO v_draft;

  INSERT INTO public.aliens (slug, display_name, eligibility_status)
  VALUES ('t4c31-archived', 'T4C31 Archived', 'archived')
  RETURNING id INTO v_archived;

  -- Cycle prevention (1, 2, 3 nodes)
  BEGIN
    UPDATE public.aliens SET base_alien_id = v_a WHERE id = v_a;
    RAISE EXCEPTION 'Expected self-reference to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: self-referencing base_alien_id rejected';
  END;

  BEGIN
    UPDATE public.aliens SET base_alien_id = v_b WHERE id = v_a;
    RAISE EXCEPTION 'Expected 2-node cycle to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: 2-node transformation cycle rejected';
  END;

  BEGIN
    UPDATE public.aliens SET base_alien_id = v_c WHERE id = v_a;
    RAISE EXCEPTION 'Expected 3-node cycle to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: 3-node transformation cycle rejected';
  END;

  -- updated_at trigger advancement
  ALTER TABLE public.aliens DISABLE TRIGGER aliens_set_updated_at;
  UPDATE public.aliens SET updated_at = pg_catalog.now() - interval '1 hour' WHERE id = v_a;
  ALTER TABLE public.aliens ENABLE TRIGGER aliens_set_updated_at;

  SELECT updated_at INTO v_old_updated_at FROM public.aliens WHERE id = v_a;
  UPDATE public.aliens SET description = 'Updated fixture desc' WHERE id = v_a;
  SELECT updated_at INTO v_new_updated_at FROM public.aliens WHERE id = v_a;
  IF v_new_updated_at IS NULL OR v_new_updated_at <= v_old_updated_at THEN
    RAISE EXCEPTION 'Expected updated_at to advance on update';
  END IF;
  RAISE NOTICE 'PASS: public.aliens updated_at trigger advanced';

  -- Multiple primary collection memberships + Master Control distinct derivation
  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES
    (v_a, v_classic_id),
    (v_a, v_af_id),
    (v_a, v_hidden_coll_id),
    (v_draft, v_classic_id),
    (v_archived, v_classic_id);

  SELECT pg_catalog.count(DISTINCT ac.alien_id)
  INTO v_master_distinct
  FROM public.alien_collections AS ac
  INNER JOIN public.collections AS c ON c.id = ac.collection_id
  INNER JOIN public.aliens AS a ON a.id = ac.alien_id
  WHERE c.is_combined = false
    AND a.id IN (v_a, v_b, v_c, v_draft, v_archived)
    AND a.eligibility_status = 'eligible';

  IF v_master_distinct <> 1 THEN
    RAISE EXCEPTION 'Expected Master Control distinct derivation to yield 1 eligible alien, got %', v_master_distinct;
  END IF;
  RAISE NOTICE 'PASS: Multiple primary memberships and distinct Master Control derivation verified';

  -- Duplicate & invalid FK checks on all 3 junction tables
  BEGIN
    INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a, v_classic_id);
    RAISE EXCEPTION 'Expected duplicate alien_collections to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_collections_pkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: duplicate alien_collections rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a, -999999);
    RAISE EXCEPTION 'Expected invalid alien_collections FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'PASS: invalid alien_collections collection_id FK rejected';
  END;

  BEGIN
    INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a, v_master_id);
    RAISE EXCEPTION 'Expected direct insert into combined collection to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: direct insert into master-control rejected';
  END;

  BEGIN
    UPDATE public.alien_collections SET collection_id = v_master_id
    WHERE alien_id = v_a AND collection_id = v_classic_id;
    RAISE EXCEPTION 'Expected update into combined collection to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: update into master-control rejected';
  END;

  BEGIN
    UPDATE public.collections SET is_combined = true, release_year = NULL WHERE id = v_classic_id;
    RAISE EXCEPTION 'Expected toggling collection with members to combined to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: toggling collection with direct memberships to combined rejected';
  END;

  INSERT INTO public.alien_colors (alien_id, color_id, role) VALUES
    (v_a, v_color_id, 'primary'),
    (v_draft, v_color_id, 'primary');

  BEGIN
    INSERT INTO public.alien_colors (alien_id, color_id, role) VALUES (v_a, v_color_id, 'secondary');
    RAISE EXCEPTION 'Expected duplicate alien_colors to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_colors_pkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: duplicate alien_colors rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_colors (alien_id, color_id, role) VALUES (v_b, -999999, 'primary');
    RAISE EXCEPTION 'Expected invalid alien_colors color_id FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'PASS: invalid alien_colors color_id FK rejected';
  END;

  BEGIN
    INSERT INTO public.alien_colors (alien_id, color_id, role) VALUES (v_b, v_color_id, 'invalid');
    RAISE EXCEPTION 'Expected invalid color role to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_colors_role_valid' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: invalid alien_colors role rejected (%)', v_con;
  END;

  INSERT INTO public.alien_abilities (alien_id, ability_id) VALUES
    (v_a, v_ability_id),
    (v_draft, v_ability_id);

  BEGIN
    INSERT INTO public.alien_abilities (alien_id, ability_id) VALUES (v_a, v_ability_id);
    RAISE EXCEPTION 'Expected duplicate alien_abilities to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_abilities_pkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: duplicate alien_abilities rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_abilities (alien_id, ability_id) VALUES (v_b, -999999);
    RAISE EXCEPTION 'Expected invalid alien_abilities ability_id FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'PASS: invalid alien_abilities ability_id FK rejected';
  END;

  -- Media security constraints (approved buckets: public-aliens, private-spoilers)
  INSERT INTO public.alien_media (
    alien_id, collection_id, media_type, bucket, object_path, mime_type, is_spoiler_safe
  )
  VALUES (
    v_a, NULL, 'portrait', 'public-aliens', 't4c31/a-safe.webp', 'image/webp', true
  )
  RETURNING id INTO v_safe_media;

  -- Legitimate private media: portrait, silhouette, transformation_audio in private-spoilers
  INSERT INTO public.alien_media (
    alien_id, collection_id, media_type, bucket, object_path, mime_type, is_spoiler_safe
  )
  VALUES
    (v_a, NULL, 'portrait', 'private-spoilers', 't4c31/a-private-portrait.webp', 'image/webp', false),
    (v_a, NULL, 'silhouette', 'private-spoilers', 't4c31/a-silhouette.webp', 'image/webp', false),
    (v_a, NULL, 'transformation_audio', 'private-spoilers', 't4c31/a-transform.mp3', 'audio/mpeg', false),
    -- Unavailable collection scoped safe portrait (must be hidden by RLS)
    (v_a, v_hidden_coll_id, 'portrait', 'public-aliens', 't4c31/a-hidden-coll.webp', 'image/webp', true),
    -- Draft & archived alien safe portraits (must be hidden by RLS)
    (v_draft, NULL, 'portrait', 'public-aliens', 't4c31/draft-safe.webp', 'image/webp', true),
    (v_archived, NULL, 'portrait', 'public-aliens', 't4c31/archived-safe.webp', 'image/webp', true);

  -- Deleting a collection referenced by alien_media must fail (ON DELETE RESTRICT)
  BEGIN
    DELETE FROM public.collections WHERE id = v_hidden_coll_id;
    RAISE EXCEPTION 'Expected deleting collection with alien_media to fail';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_media_collection_id_fkey' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: deleting collection with media restricted (%)', v_con;
  END;

  -- Contradictory bucket / type / safety combinations
  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'silhouette', 'public-aliens', 't4c31/bad-sil-pub.webp', 'image/webp', true);
    RAISE EXCEPTION 'Expected spoiler-safe silhouette in public-aliens to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_media_bucket_type_safety' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: silhouette in public-aliens rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'transformation_audio', 'public-aliens', 't4c31/bad-audio-pub.mp3', 'audio/mpeg', true);
    RAISE EXCEPTION 'Expected spoiler-safe transformation_audio to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_media_bucket_type_safety' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: transformation_audio in public-aliens rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'portrait', 'private-spoilers', 't4c31/bad-priv-safe.webp', 'image/webp', true);
    RAISE EXCEPTION 'Expected private-spoilers marked spoiler-safe to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_media_bucket_type_safety' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: private-spoilers marked spoiler-safe rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'portrait', 'public-media', 't4c31/bad-bucket.webp', 'image/webp', true);
    RAISE EXCEPTION 'Expected unapproved bucket to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con NOT IN ('alien_media_bucket_valid', 'alien_media_bucket_type_safety') THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: unapproved bucket rejected (%)', v_con;
  END;

  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'sfx', 'public-aliens', 't4c31/click.mp3', 'audio/mpeg', true);
    RAISE EXCEPTION 'Expected sfx media_type to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con NOT IN ('alien_media_type_valid', 'alien_media_bucket_type_safety') THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS: generic sfx rejected (%)', v_con;
  END;

  -- Invalid relative object paths (absolute URL, signed URL, traversal, empty segment, leading slash)
  FOR v_con IN SELECT unnest(ARRAY[
    'https://example.com/a.webp',
    't4c31/a.webp?token=secret',
    '../t4c31/a.webp',
    't4c31/../a.webp',
    '/t4c31/a.webp',
    't4c31//a.webp',
    't4c31/a.webp/'
  ]) LOOP
    BEGIN
      INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
      VALUES (v_a, 'portrait', 'public-aliens', v_con, 'image/webp', true);
      RAISE EXCEPTION 'Expected invalid object_path "%" to fail', v_con;
    EXCEPTION WHEN check_violation THEN
      NULL;
    END;
  END LOOP;
  RAISE NOTICE 'PASS: 7 invalid object_path formats rejected (absolute/signed URL, traversal, empty/leading/trailing slash)';

  -- Duplicate (bucket, object_path)
  BEGIN
    INSERT INTO public.alien_media (alien_id, media_type, bucket, object_path, mime_type, is_spoiler_safe)
    VALUES (v_a, 'portrait', 'public-aliens', 't4c31/a-safe.webp', 'image/webp', true);
    RAISE EXCEPTION 'Expected duplicate (bucket, object_path) to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_media_bucket_object_unique' THEN RAISE EXCEPTION 'Unexpected constraint: %', v_con; END IF;
    RAISE NOTICE 'PASS: duplicate (bucket, object_path) rejected (%)', v_con;
  END;

  -- Save fixture IDs for role-based RLS checks
  INSERT INTO _t4c31_ids (key, id) VALUES
    ('species', v_species_id),
    ('planet', v_planet_id),
    ('color', v_color_id),
    ('ability', v_ability_id),
    ('hidden_coll', v_hidden_coll_id),
    ('a', v_a),
    ('b', v_b),
    ('c', v_c),
    ('draft', v_draft),
    ('archived', v_archived),
    ('safe_media', v_safe_media);
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Role-based RLS & restricted column checks (anon + authenticated)
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_role text;
  v_a bigint;
  v_b bigint;
  v_c bigint;
  v_draft bigint;
  v_archived bigint;
  v_hidden_coll bigint;
  v_safe_media bigint;
  v_species bigint;
  v_planet bigint;
  v_color bigint;
  v_ability bigint;
  v_count integer;
BEGIN
  SELECT id INTO v_a FROM _t4c31_ids WHERE key = 'a';
  SELECT id INTO v_b FROM _t4c31_ids WHERE key = 'b';
  SELECT id INTO v_c FROM _t4c31_ids WHERE key = 'c';
  SELECT id INTO v_draft FROM _t4c31_ids WHERE key = 'draft';
  SELECT id INTO v_archived FROM _t4c31_ids WHERE key = 'archived';
  SELECT id INTO v_hidden_coll FROM _t4c31_ids WHERE key = 'hidden_coll';
  SELECT id INTO v_safe_media FROM _t4c31_ids WHERE key = 'safe_media';
  SELECT id INTO v_species FROM _t4c31_ids WHERE key = 'species';
  SELECT id INTO v_planet FROM _t4c31_ids WHERE key = 'planet';
  SELECT id INTO v_color FROM _t4c31_ids WHERE key = 'color';
  SELECT id INTO v_ability FROM _t4c31_ids WHERE key = 'ability';

  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    EXECUTE pg_catalog.format('SET LOCAL ROLE %I', v_role);

    -- Collections: hidden unavailable fixture must NOT be visible
    IF EXISTS (SELECT 1 FROM public.collections WHERE id = v_hidden_coll) THEN
      RAISE EXCEPTION '% should not see unavailable collection %', v_role, v_hidden_coll;
    END IF;

    -- Reference tables: fixture rows visible
    IF NOT EXISTS (SELECT 1 FROM public.species WHERE id = v_species)
      OR NOT EXISTS (SELECT 1 FROM public.planets WHERE id = v_planet)
      OR NOT EXISTS (SELECT 1 FROM public.colors WHERE id = v_color)
      OR NOT EXISTS (SELECT 1 FROM public.abilities WHERE id = v_ability) THEN
      RAISE EXCEPTION '% should see public reference fixture rows', v_role;
    END IF;

    -- Aliens: eligible visible; draft & archived hidden
    SELECT pg_catalog.count(*) INTO v_count
    FROM public.aliens WHERE id IN (v_a, v_b, v_c, v_draft, v_archived);
    IF v_count <> 3 THEN
      RAISE EXCEPTION '% expected 3 eligible fixture aliens, got %', v_role, v_count;
    END IF;
    IF EXISTS (SELECT 1 FROM public.aliens WHERE id IN (v_draft, v_archived)) THEN
      RAISE EXCEPTION '% saw draft or archived alien', v_role;
    END IF;

    -- Junctions: only eligible + available visible
    SELECT pg_catalog.count(*) INTO v_count
    FROM public.alien_collections WHERE alien_id IN (v_a, v_draft, v_archived);
    IF v_count <> 2 THEN
      RAISE EXCEPTION '% expected 2 visible alien_collections rows, got %', v_role, v_count;
    END IF;
    SELECT pg_catalog.count(*) INTO v_count
    FROM public.alien_colors WHERE alien_id IN (v_a, v_draft);
    IF v_count <> 1 THEN
      RAISE EXCEPTION '% expected 1 visible alien_colors row, got %', v_role, v_count;
    END IF;
    SELECT pg_catalog.count(*) INTO v_count
    FROM public.alien_abilities WHERE alien_id IN (v_a, v_draft);
    IF v_count <> 1 THEN
      RAISE EXCEPTION '% expected 1 visible alien_abilities row, got %', v_role, v_count;
    END IF;

    -- Media: ONLY v_safe_media visible among all 7 fixture media rows
    SELECT pg_catalog.count(*) INTO v_count
    FROM public.alien_media WHERE alien_id IN (v_a, v_draft, v_archived);
    IF v_count <> 1 OR NOT EXISTS (SELECT 1 FROM public.alien_media WHERE id = v_safe_media) THEN
      RAISE EXCEPTION '% expected ONLY safe_media (%) visible, got count %', v_role, v_safe_media, v_count;
    END IF;

    -- Restricted editorial column denied
    BEGIN
      PERFORM metadata FROM public.aliens LIMIT 1;
      RAISE EXCEPTION '% should not be able to SELECT public.aliens.metadata', v_role;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;

    -- Writes denied
    BEGIN
      INSERT INTO public.species (slug, name) VALUES ('hack-species', 'Hack Species');
      RAISE EXCEPTION '% should not be able to INSERT into public.species', v_role;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;

    EXECUTE 'RESET ROLE';
    RAISE NOTICE 'PASS: % RLS visibility, metadata denial, and write denial verified', v_role;
  END LOOP;
END;
$$;

ROLLBACK;
