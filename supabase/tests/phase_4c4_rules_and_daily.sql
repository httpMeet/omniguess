\set ON_ERROR_STOP on

-- Phase 4C.4 — Game Rules, Dataset Revisions, Protected Hints & Daily Challenges
--
-- Runs entirely inside BEGIN; ... ROLLBACK; using synthetic neutral fixtures.
-- Future-proof: verifies named tables individually instead of fixed global counts.

BEGIN;

-- ---------------------------------------------------------------------------
-- A. Schema, indexes, RLS, and permission hardening
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tbl text;
  v_fn text;
  v_role text;
  v_seq text;
  v_tables text[] := ARRAY[
    'private.game_rule_versions',
    'private.alien_hints',
    'private.alien_dataset_revisions',
    'private.daily_challenge_batches',
    'private.daily_challenges'
  ];
  v_fns text[] := ARRAY[
    'private.is_valid_json_nonneg_int(jsonb)',
    'private.is_valid_hint_thresholds(jsonb, smallint)',
    'private.is_valid_scoring_config(jsonb)',
    'private.is_valid_attribute_snapshot(jsonb)',
    'private.is_valid_hints_snapshot(jsonb)',
    'private.prevent_rule_version_mutation()',
    'private.prevent_dataset_revision_mutation()',
    'private.validate_dataset_revision_publication()',
    'private.validate_daily_challenge_integrity()',
    'private.prevent_published_daily_challenge_delete()'
  ];
  v_rls boolean;
BEGIN
  FOREACH v_tbl IN ARRAY v_tables LOOP
    IF pg_catalog.to_regclass(v_tbl) IS NULL THEN
      RAISE EXCEPTION 'Required table % is missing', v_tbl;
    END IF;

    SELECT c.relrowsecurity INTO v_rls
    FROM pg_catalog.pg_class AS c
    WHERE c.oid = pg_catalog.to_regclass(v_tbl);
    IF v_rls IS NOT TRUE THEN
      RAISE EXCEPTION 'Expected RLS enabled on %', v_tbl;
    END IF;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
      IF pg_catalog.has_table_privilege(v_role, v_tbl, 'SELECT')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'INSERT')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'UPDATE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'DELETE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'TRUNCATE') THEN
        RAISE EXCEPTION 'Unexpected privilege for % on %', v_role, v_tbl;
      END IF;
    END LOOP;
  END LOOP;

  -- Sequences must not be accessible to anon/authenticated
  FOR v_seq IN
    SELECT unnest(ARRAY[
      pg_catalog.pg_get_serial_sequence('private.game_rule_versions', 'version'),
      pg_catalog.pg_get_serial_sequence('private.alien_hints', 'id'),
      pg_catalog.pg_get_serial_sequence('private.daily_challenge_batches', 'id'),
      pg_catalog.pg_get_serial_sequence('private.daily_challenges', 'id')
    ])
  LOOP
    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
      IF pg_catalog.has_sequence_privilege(v_role, v_seq, 'USAGE')
        OR pg_catalog.has_sequence_privilege(v_role, v_seq, 'SELECT')
        OR pg_catalog.has_sequence_privilege(v_role, v_seq, 'UPDATE') THEN
        RAISE EXCEPTION 'Unexpected sequence privilege for % on %', v_role, v_seq;
      END IF;
    END LOOP;
  END LOOP;

  FOREACH v_fn IN ARRAY v_fns LOOP
    IF pg_catalog.has_function_privilege('anon', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('authenticated', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('public', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Unexpected EXECUTE privilege on %', v_fn;
    END IF;
  END LOOP;

  -- Required indexes exist
  IF pg_catalog.to_regclass('private.game_rule_versions_single_active_uidx') IS NULL
    OR pg_catalog.to_regclass('private.alien_dataset_revisions_alien_id_idx') IS NULL
    OR pg_catalog.to_regclass('private.daily_challenge_batches_status_created_idx') IS NULL
    OR pg_catalog.to_regclass('private.daily_challenges_batch_id_idx') IS NULL THEN
    RAISE EXCEPTION 'One or more required Phase 4C.4 indexes are missing';
  END IF;

  RAISE NOTICE 'PASS [A]: 5 private tables, RLS, table/sequence/function privileges, and indexes verified';
END;
$$;

-- Verify anon & authenticated denied direct SELECT
DO $$
DECLARE
  v_role text;
BEGIN
  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    EXECUTE pg_catalog.format('SET LOCAL ROLE %I', v_role);
    BEGIN
      PERFORM 1 FROM private.daily_challenges LIMIT 1;
      RAISE EXCEPTION '% should not access private.daily_challenges', v_role;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;
    BEGIN
      PERFORM 1 FROM private.alien_hints LIMIT 1;
      RAISE EXCEPTION '% should not access private.alien_hints', v_role;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;
    EXECUTE 'RESET ROLE';
  END LOOP;
  RAISE NOTICE 'PASS [A]: anon & authenticated denied direct SELECT on private tables';
END;
$$;

-- ---------------------------------------------------------------------------
-- B. private.game_rule_versions
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_active_count integer;
  v_v1 integer;
  v_v2 integer;
  v_con text;
BEGIN
  SELECT pg_catalog.count(*) INTO v_active_count
  FROM private.game_rule_versions WHERE is_active = true;
  IF v_active_count <> 1 THEN
    RAISE EXCEPTION 'Expected exactly 1 active rule version, found %', v_active_count;
  END IF;

  SELECT version INTO v_v1
  FROM private.game_rule_versions
  WHERE is_active = true
    AND max_guesses = 10
    AND (hint_thresholds ->> 'small')::int = 3
    AND (hint_thresholds ->> 'detailed')::int = 5
    AND (hint_thresholds ->> 'silhouette')::int = 7
    AND (hint_thresholds ->> 'first_letter')::int = 9
    AND (scoring_config ->> 'starting_score')::int = 1000
    AND (scoring_config ->> 'incorrect_guess_penalty')::int = 70
    AND (scoring_config -> 'hint_penalties' ->> 'small')::int = 50
    AND (scoring_config -> 'hint_penalties' ->> 'detailed')::int = 75
    AND (scoring_config -> 'hint_penalties' ->> 'silhouette')::int = 100
    AND (scoring_config -> 'hint_penalties' ->> 'first_letter')::int = 125
    AND (scoring_config ->> 'first_attempt_bonus')::int = 250
    AND (scoring_config ->> 'loss_score')::int = 0
    AND (scoring_config ->> 'minimum_score')::int = 0
    AND (scoring_config ->> 'maximum_score')::int = 1250;

  IF v_v1 IS NULL THEN
    RAISE EXCEPTION 'Seeded active rule version does not match approved D2/D3 values';
  END IF;
  RAISE NOTICE 'PASS [B]: Approved active v1 configuration verified (version=%)', v_v1;

  -- Duplicate active rule version rejected
  BEGIN
    INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
    SELECT max_guesses, hint_thresholds, scoring_config, true
    FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected duplicate active rule version to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'game_rule_versions_single_active_uidx' THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS [B]: Duplicate active rule version rejected (%)', v_con;
  END;

  -- Invalid max_guesses rejected
  BEGIN
    INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
    SELECT 0, hint_thresholds, scoring_config, false
    FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected max_guesses=0 to fail';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con NOT IN ('game_rule_versions_max_guesses_range', 'game_rule_versions_hint_thresholds_valid') THEN
      RAISE EXCEPTION 'Unexpected constraint: %', v_con;
    END IF;
    RAISE NOTICE 'PASS [B]: Invalid max_guesses rejected (%)', v_con;
  END;

  -- Non-increasing thresholds rejected
  BEGIN
    INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
    SELECT 10, '{"small":5,"detailed":5,"silhouette":7,"first_letter":9}'::jsonb, scoring_config, false
    FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected non-increasing thresholds to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS [B]: Non-increasing hint thresholds rejected';
  END;

  -- Threshold >= max_guesses rejected
  BEGIN
    INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
    SELECT 10, '{"small":3,"detailed":5,"silhouette":7,"first_letter":10}'::jsonb, scoring_config, false
    FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected threshold == max_guesses to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS [B]: Out-of-bounds hint threshold rejected';
  END;

  -- Malformed scoring_config (negative penalty) rejected
  BEGIN
    INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
    SELECT 10, hint_thresholds,
      jsonb_set(scoring_config, '{incorrect_guess_penalty}', '-10'::jsonb), false
    FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected negative scoring penalty to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS [B]: Negative scoring penalty rejected';
  END;

  -- Historical configuration mutation rejected
  BEGIN
    UPDATE private.game_rule_versions SET max_guesses = 12 WHERE version = v_v1;
    RAISE EXCEPTION 'Expected rule config mutation to fail';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS [B]: Rule version configuration update rejected';
  END;

  -- Deletion of historical rule version rejected
  BEGIN
    DELETE FROM private.game_rule_versions WHERE version = v_v1;
    RAISE EXCEPTION 'Expected rule version delete to fail';
  EXCEPTION WHEN restrict_violation THEN
    RAISE NOTICE 'PASS [B]: Rule version deletion rejected';
  END;

  -- Valid inactive v2 with explicitly disabled hint types, then transactional switch
  INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
  SELECT 10, '{"small":3,"detailed":5,"silhouette":null,"first_letter":null}'::jsonb, scoring_config, false
  FROM private.game_rule_versions WHERE version = v_v1
  RETURNING version INTO v_v2;

  UPDATE private.game_rule_versions SET is_active = false WHERE version = v_v1;
  UPDATE private.game_rule_versions SET is_active = true WHERE version = v_v2;
  IF NOT EXISTS (SELECT 1 FROM private.game_rule_versions WHERE version = v_v2 AND is_active = true) THEN
    RAISE EXCEPTION 'Expected v2 to be active after switch';
  END IF;
  -- Restore v1 active
  UPDATE private.game_rule_versions SET is_active = false WHERE version = v_v2;
  UPDATE private.game_rule_versions SET is_active = true WHERE version = v_v1;
  RAISE NOTICE 'PASS [B]: Disabled hint version creation & transactional activation switch verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- C–F. Hints, Dataset Revisions, Batches, and Daily Challenges
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_classic_id bigint;
  v_af_id bigint;
  v_master_id bigint;
  v_rule_v1 integer;
  v_a bigint;
  v_b bigint;
  v_snap_a jsonb;
  v_snap_b jsonb;
  v_hints_snap jsonb;
  v_batch_id bigint;
  v_dc_pub bigint;
  v_dc_draft bigint;
  v_dc_mc bigint;
  v_default_enabled boolean;
  v_con text;
BEGIN
  SELECT id INTO v_classic_id FROM public.collections WHERE slug = 'classic';
  SELECT id INTO v_af_id FROM public.collections WHERE slug = 'alien-force';
  SELECT id INTO v_master_id FROM public.collections WHERE slug = 'master-control';
  SELECT version INTO v_rule_v1 FROM private.game_rule_versions WHERE is_active = true;

  INSERT INTO public.aliens (slug, display_name, eligibility_status)
  VALUES ('t4c4-alpha', 'Test Alpha', 'eligible') RETURNING id INTO v_a;
  INSERT INTO public.aliens (slug, display_name, eligibility_status)
  VALUES ('t4c4-beta', 'Test Beta', 'eligible') RETURNING id INTO v_b;
  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a, v_classic_id);

  -- [C] Hint integrity
  INSERT INTO private.alien_hints (alien_id, hint_type, content)
  VALUES (v_a, 'small', 'Short clue for test alpha')
  RETURNING is_enabled INTO v_default_enabled;
  IF v_default_enabled IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Expected hint is_enabled default to be false';
  END IF;

  INSERT INTO private.alien_hints (alien_id, hint_type, content, is_enabled) VALUES
    (v_a, 'detailed', 'Detailed clue for test alpha', true),
    (v_a, 'silhouette', 'spoilers/t4c4/alpha-sil.webp', true),
    (v_a, 'first_letter', 'T', true);

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content)
    VALUES (v_a, 'small', 'Duplicate clue');
    RAISE EXCEPTION 'Expected duplicate hint_type to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'alien_hints_alien_type_unique' THEN RAISE EXCEPTION 'Unexpected: %', v_con; END IF;
  END;

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content) VALUES (-99999, 'small', 'Missing');
    RAISE EXCEPTION 'Expected missing alien FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content) VALUES (v_b, 'small', '   ');
    RAISE EXCEPTION 'Expected blank hint content to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content) VALUES (v_b, 'mega', 'Invalid type');
    RAISE EXCEPTION 'Expected invalid hint type to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content) VALUES (v_b, 'first_letter', 'AB');
    RAISE EXCEPTION 'Expected multi-char first_letter to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_hints (alien_id, hint_type, content)
    VALUES (v_b, 'silhouette', 'https://example.com/signed.webp?token=abc');
    RAISE EXCEPTION 'Expected absolute/signed URL silhouette to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  RAISE NOTICE 'PASS [C]: Hint types, defaults, uniqueness, FK, format, and silhouette path checks verified';

  -- [D] Dataset revisions (canonical strict JSON contract + publication trigger)
  INSERT INTO public.aliens (slug, display_name, eligibility_status)
  VALUES ('t4c4-draft', 'Test Draft', 'draft');

  v_snap_a := jsonb_build_object(
    'slug', 't4c4-alpha',
    'display_name', 'Test Alpha',
    'species', 'synthetic-species',
    'home_planet', null,
    'colors', '[{"slug":"green","role":"primary"},{"slug":"black","role":"secondary"}]'::jsonb,
    'height_status', 'exact',
    'height_cm', 180,
    'height_max_cm', null,
    'arm_count', 2,
    'can_fly', false,
    'abilities', '["energy-beam"]'::jsonb,
    'transformation_type', 'standard',
    'collections', '["classic"]'::jsonb
  );
  v_snap_b := jsonb_build_object(
    'slug', 't4c4-beta',
    'display_name', 'Test Beta',
    'species', null,
    'home_planet', null,
    'colors', '[]'::jsonb,
    'height_status', 'unknown',
    'height_cm', null,
    'height_max_cm', null,
    'arm_count', null,
    'can_fly', null,
    'abilities', '[]'::jsonb,
    'transformation_type', 'variant',
    'collections', '[]'::jsonb
  );
  v_hints_snap := '{"small":"Short clue","detailed":"Detailed clue","silhouette":"spoilers/t4c4/alpha-sil.webp","first_letter":"T"}'::jsonb;

  -- Valid single primary membership (v_a) and valid zero-membership (v_b)
  INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
  VALUES (9901, v_a, v_snap_a, v_hints_snap), (9901, v_b, v_snap_b, '{}'::jsonb);

  -- Valid multiple primary memberships (v_a in classic + alien-force)
  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a, v_af_id);
  INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
  VALUES (9903, v_a, jsonb_set(v_snap_a, '{collections}', '["classic","alien-force"]'::jsonb), v_hints_snap);
  DELETE FROM public.alien_collections WHERE alien_id = v_a AND collection_id = v_af_id;

  -- Publication trigger rejections: duplicate, nonexistent, master-control, fabricated, ineligible, slug mismatch
  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, jsonb_set(v_snap_a, '{collections}', '["classic","classic"]'::jsonb), '{}'::jsonb);
    RAISE EXCEPTION 'Expected duplicate collection slug to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, jsonb_set(v_snap_a, '{collections}', '["nonexistent-era"]'::jsonb), '{}'::jsonb);
    RAISE EXCEPTION 'Expected nonexistent collection slug to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, jsonb_set(v_snap_a, '{collections}', '["master-control"]'::jsonb), '{}'::jsonb);
    RAISE EXCEPTION 'Expected direct master-control membership in snapshot to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, jsonb_set(v_snap_a, '{collections}', '["alien-force"]'::jsonb), '{}'::jsonb);
    RAISE EXCEPTION 'Expected fabricated collection membership to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (
      9902,
      (SELECT id FROM public.aliens WHERE slug = 't4c4-draft'),
      jsonb_set(v_snap_b, '{slug}', '"t4c4-draft"'::jsonb),
      '{}'::jsonb
    );
    RAISE EXCEPTION 'Expected ineligible draft alien publication to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, jsonb_set(v_snap_a, '{slug}', '"wrong-slug"'::jsonb), '{}'::jsonb);
    RAISE EXCEPTION 'Expected mismatched snapshot slug to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Strict JSON validation: colors, abilities, species/planet objects, display_name, overflow, extra key
  FOR v_con IN SELECT unnest(ARRAY[
    jsonb_set(v_snap_a, '{colors}', '[{"slug":"green","role":"primary"},{"slug":"green","role":"secondary"}]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '[{"slug":"green","role":"invalid"}]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '[{"role":"primary"}]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '[{"slug":"green"}]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '[123]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '[null]'::jsonb)::text,
    jsonb_set(v_snap_a, '{colors}', '["green"]'::jsonb)::text,
    jsonb_set(v_snap_a, '{abilities}', '["beam","beam"]'::jsonb)::text,
    jsonb_set(v_snap_a, '{abilities}', '["Bad_Slug"]'::jsonb)::text,
    jsonb_set(v_snap_a, '{abilities}', '[null]'::jsonb)::text,
    jsonb_set(v_snap_a, '{species}', '{"slug":"foo"}'::jsonb)::text,
    jsonb_set(v_snap_a, '{home_planet}', '{"name":"Mars"}'::jsonb)::text,
    jsonb_set(v_snap_a, '{display_name}', '"  Leading Space"'::jsonb)::text,
    jsonb_set(v_snap_a, '{height_cm}', '10000.00'::jsonb)::text,
    jsonb_set(v_snap_a, '{arm_count}', '40000'::jsonb)::text,
    (v_snap_a || '{"unexpected_extra":true}'::jsonb)::text
  ]) LOOP
    BEGIN
      INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
      VALUES (9902, v_a, v_con::jsonb, '{}'::jsonb);
      RAISE EXCEPTION 'Expected invalid snapshot JSON to fail: %', v_con;
    EXCEPTION WHEN check_violation THEN
      NULL;
    END;
  END LOOP;
  RAISE NOTICE 'PASS [D]: 16 strict canonical JSON rejections + 6 publication trigger rejections verified';

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9901, v_a, v_snap_a, v_hints_snap);
    RAISE EXCEPTION 'Expected duplicate composite PK to fail';
  EXCEPTION WHEN unique_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (0, v_a, v_snap_a, v_hints_snap);
    RAISE EXCEPTION 'Expected dataset_version=0 to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, -99999, v_snap_a, v_hints_snap);
    RAISE EXCEPTION 'Expected missing alien FK to fail';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
    VALUES (9902, v_a, '{"slug":"missing-keys"}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected malformed snapshot to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    UPDATE private.alien_dataset_revisions SET hints_snapshot = '{}'::jsonb
    WHERE dataset_version = 9901 AND alien_id = v_a;
    RAISE EXCEPTION 'Expected snapshot UPDATE to fail';
  EXCEPTION WHEN restrict_violation THEN NULL; END;

  BEGIN
    DELETE FROM private.alien_dataset_revisions
    WHERE dataset_version = 9901 AND alien_id = v_a;
    RAISE EXCEPTION 'Expected snapshot DELETE to fail';
  EXCEPTION WHEN restrict_violation THEN NULL; END;

  -- Live catalog edit must NOT alter stored snapshot
  UPDATE public.aliens SET display_name = 'Renamed Alpha' WHERE id = v_a;
  DELETE FROM public.alien_collections WHERE alien_id = v_a AND collection_id = v_classic_id;
  IF (SELECT attribute_snapshot ->> 'display_name' FROM private.alien_dataset_revisions WHERE dataset_version = 9901 AND alien_id = v_a) <> 'Test Alpha' THEN
    RAISE EXCEPTION 'Live edit mutated stored snapshot!';
  END IF;
  RAISE NOTICE 'PASS [D]: Dataset revisions schema, immutability, and isolation from live edits verified';

  -- [E] Daily challenge batches
  INSERT INTO private.daily_challenge_batches (start_date_utc, end_date_utc, generated_count, status, error_summary)
  VALUES ('2099-01-01', '2099-01-15', 10, 'partial', 'Insufficient eligible aliens for 5 dates')
  RETURNING id INTO v_batch_id;

  BEGIN
    INSERT INTO private.daily_challenge_batches (start_date_utc, end_date_utc)
    VALUES ('2099-02-10', '2099-02-01');
    RAISE EXCEPTION 'Expected end_date < start_date to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.daily_challenge_batches (start_date_utc, end_date_utc, generated_count)
    VALUES ('2099-02-01', '2099-02-02', -1);
    RAISE EXCEPTION 'Expected negative generated_count to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.daily_challenge_batches (start_date_utc, end_date_utc, status)
    VALUES ('2099-02-01', '2099-02-02', 'running');
    RAISE EXCEPTION 'Expected invalid batch status to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  RAISE NOTICE 'PASS [E]: Daily challenge batches constraints and partial retry support verified';

  -- [F] Daily challenges
  -- Valid primary collection challenge (even AFTER live alien_collections row was deleted!)
  INSERT INTO private.daily_challenges (
    collection_id, challenge_date, target_alien_id, dataset_version, rule_version, batch_id, is_published
  )
  VALUES (v_classic_id, '2099-01-01', v_a, 9901, v_rule_v1, v_batch_id, true)
  RETURNING id INTO v_dc_pub;

  -- Valid Master Control challenge on the SAME date using primary-member alien (no direct MC link)
  INSERT INTO private.daily_challenges (
    collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
  )
  VALUES (v_master_id, '2099-01-01', v_a, 9901, v_rule_v1, true)
  RETURNING id INTO v_dc_mc;

  -- Duplicate (collection_id, challenge_date) rejected
  BEGIN
    INSERT INTO private.daily_challenges (
      collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
    )
    VALUES (v_classic_id, '2099-01-01', v_a, 9901, v_rule_v1, true);
    RAISE EXCEPTION 'Expected duplicate (collection_id, challenge_date) to fail';
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_con = CONSTRAINT_NAME;
    IF v_con <> 'daily_challenges_collection_date_unique' THEN RAISE EXCEPTION 'Unexpected: %', v_con; END IF;
  END;

  -- Invalid collection membership in snapshot rejected (v_a not in alien-force)
  BEGIN
    INSERT INTO private.daily_challenges (
      collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
    )
    VALUES (v_af_id, '2099-01-02', v_a, 9901, v_rule_v1, true);
    RAISE EXCEPTION 'Expected wrong primary collection membership to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Master Control with alien belonging to ZERO primary collections in snapshot rejected
  BEGIN
    INSERT INTO private.daily_challenges (
      collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
    )
    VALUES (v_master_id, '2099-01-02', v_b, 9901, v_rule_v1, true);
    RAISE EXCEPTION 'Expected Master Control alien with no primary collections to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Missing dataset revision / rule_version / target rejected
  BEGIN
    INSERT INTO private.daily_challenges (
      collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
    )
    VALUES (v_classic_id, '2099-01-03', v_a, 99999, v_rule_v1, true);
    RAISE EXCEPTION 'Expected missing dataset revision to fail';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.daily_challenges (
      collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
    )
    VALUES (v_classic_id, '2099-01-03', v_a, 9901, -999, true);
    RAISE EXCEPTION 'Expected missing rule_version to fail';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  -- Published challenge immutability (target, rule, dataset, unpublish, delete)
  BEGIN
    UPDATE private.daily_challenges SET target_alien_id = v_b WHERE id = v_dc_pub;
    RAISE EXCEPTION 'Expected published target overwrite to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    UPDATE private.daily_challenges SET dataset_version = 9902 WHERE id = v_dc_pub;
    RAISE EXCEPTION 'Expected published dataset_version change to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    UPDATE private.daily_challenges SET is_published = false WHERE id = v_dc_pub;
    RAISE EXCEPTION 'Expected unpublishing daily challenge to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    DELETE FROM private.daily_challenges WHERE id = v_dc_pub;
    RAISE EXCEPTION 'Expected deleting published daily challenge to fail';
  EXCEPTION WHEN restrict_violation THEN NULL; END;

  -- Deleting batch nulls batch_id on published challenge cleanly (bookkeeping allowed)
  DELETE FROM private.daily_challenge_batches WHERE id = v_batch_id;
  IF (SELECT batch_id FROM private.daily_challenges WHERE id = v_dc_pub) IS NOT NULL THEN
    RAISE EXCEPTION 'Expected batch_id to be NULL after batch deletion';
  END IF;

  -- Unpublished draft editing & publishing
  INSERT INTO private.daily_challenges (
    collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published
  )
  VALUES (v_classic_id, '2099-01-10', v_a, 9901, v_rule_v1, false)
  RETURNING id INTO v_dc_draft;

  UPDATE private.daily_challenges SET challenge_date = '2099-01-11', is_published = true
  WHERE id = v_dc_draft;

  RAISE NOTICE 'PASS [F]: Daily challenge snapshot validation, Master Control, immutability, batch FK, and draft publish verified';
END;
$$;

ROLLBACK;
