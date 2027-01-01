\set ON_ERROR_STOP on

-- Phase 4C.5 / 4C.5.1 — Hardened Gameplay Integrity, Ownership & Anonymization Tests
--
-- Runs entirely inside BEGIN; ... ROLLBACK; using internally consistent synthetic fixtures.

BEGIN;

-- ---------------------------------------------------------------------------
-- H. Security, RLS, privileges & omniguess_definer audit
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tbl text;
  v_fn text;
  v_role text;
  v_seq text;
  v_tables text[] := ARRAY[
    'private.game_sessions',
    'private.game_guesses',
    'private.game_hint_usage',
    'private.game_results'
  ];
  v_fns text[] := ARRAY[
    'private.lock_alien_for_membership_change()',
    'private.validate_game_session_lifecycle()',
    'private.validate_game_guess_insert()',
    'private.prevent_game_guess_update()',
    'private.validate_game_hint_usage_insert()',
    'private.prevent_game_hint_usage_update()',
    'private.validate_game_result_integrity()',
    'private.trg_anonymize_deleted_user()',
    'private.trg_anonymize_deleted_guest()'
  ];
  v_rls boolean;
  v_super boolean;
  v_bypass boolean;
  v_canlogin boolean;
BEGIN
  FOREACH v_tbl IN ARRAY v_tables LOOP
    IF pg_catalog.to_regclass(v_tbl) IS NULL THEN
      RAISE EXCEPTION 'Required table % is missing', v_tbl;
    END IF;
    SELECT c.relrowsecurity INTO v_rls FROM pg_catalog.pg_class c WHERE c.oid = pg_catalog.to_regclass(v_tbl);
    IF v_rls IS NOT TRUE THEN RAISE EXCEPTION 'RLS not enabled on %', v_tbl; END IF;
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

  FOR v_seq IN
    SELECT unnest(ARRAY[
      pg_catalog.pg_get_serial_sequence('private.game_guesses', 'id'),
      pg_catalog.pg_get_serial_sequence('private.game_hint_usage', 'id')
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

  SELECT rolsuper, rolbypassrls, rolcanlogin
  INTO v_super, v_bypass, v_canlogin
  FROM pg_catalog.pg_roles WHERE rolname = 'omniguess_definer';
  IF v_super OR v_bypass OR v_canlogin THEN
    RAISE EXCEPTION 'omniguess_definer must be NOLOGIN, NOSUPERUSER, NOBYPASSRLS';
  END IF;
  IF pg_catalog.has_schema_privilege('omniguess_definer', 'private', 'CREATE') THEN
    RAISE EXCEPTION 'omniguess_definer must not retain CREATE on private';
  END IF;

  RAISE NOTICE 'PASS [H]: RLS, table/sequence/function privileges, and omniguess_definer verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- A–G. Hardened gameplay integrity tests
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_classic_id bigint;
  v_af_id bigint;
  v_master_id bigint;
  v_rule_v1 integer;
  v_rule_dis integer;
  v_u1 uuid := '00000000-0000-0000-0000-00000004c501';
  v_u2 uuid := '00000000-0000-0000-0000-00000004c502';
  v_g1 uuid;
  v_g2 uuid;
  v_g3 uuid;
  v_a1 bigint;
  v_a2 bigint;
  v_a_af bigint;
  v_a_unpub bigint;
  v_hint_a1 bigint;
  v_dc_pub bigint;
  v_s_reg_daily uuid;
  v_s_guest_daily uuid;
  v_s_guest_win uuid;
  v_s_guest_active uuid;
  v_s_guest_conv uuid;
  v_s_unlim_1 uuid;
  v_s_unlim_active uuid;
  v_s_disabled_hint uuid;
  v_r_reg uuid;
  v_r_guest_loss uuid;
  v_r_guest_win uuid;
  v_idem uuid := pg_catalog.gen_random_uuid();
  v_t0 timestamptz := pg_catalog.now() - interval '10 minutes';
  v_t1 timestamptz := pg_catalog.now() - interval '5 minutes';
BEGIN
  SELECT id INTO v_classic_id FROM public.collections WHERE slug = 'classic';
  SELECT id INTO v_af_id FROM public.collections WHERE slug = 'alien-force';
  SELECT id INTO v_master_id FROM public.collections WHERE slug = 'master-control';
  SELECT version INTO v_rule_v1 FROM private.game_rule_versions WHERE is_active = true;

  -- Inactive rule version with silhouette & first_letter disabled
  INSERT INTO private.game_rule_versions (max_guesses, hint_thresholds, scoring_config, is_active)
  SELECT 10, '{"small":3,"detailed":5,"silhouette":null,"first_letter":null}'::jsonb, scoring_config, false
  FROM private.game_rule_versions WHERE version = v_rule_v1
  RETURNING version INTO v_rule_dis;

  INSERT INTO auth.users (id, email) VALUES (v_u1, 't4c51-u1@example.invalid'), (v_u2, 't4c51-u2@example.invalid');
  INSERT INTO public.profiles (id, username) VALUES (v_u1, 't4c51user1'), (v_u2, 't4c51user2');
  INSERT INTO private.guest_sessions (token_hash) VALUES (pg_catalog.repeat('1', 64)) RETURNING id INTO v_g1;
  INSERT INTO private.guest_sessions (token_hash) VALUES (pg_catalog.repeat('2', 64)) RETURNING id INTO v_g2;
  INSERT INTO private.guest_sessions (token_hash) VALUES (pg_catalog.repeat('3', 64)) RETURNING id INTO v_g3;

  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES
    ('t4c51-a1', 'Test A1', 'eligible') RETURNING id INTO v_a1;
  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES
    ('t4c51-a2', 'Test A2', 'eligible') RETURNING id INTO v_a2;
  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES
    ('t4c51-af', 'Test AF', 'eligible') RETURNING id INTO v_a_af;
  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES
    ('t4c51-unpub', 'Test Unpub', 'eligible') RETURNING id INTO v_a_unpub;

  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES
    (v_a1, v_classic_id),
    (v_a2, v_classic_id),
    (v_a_af, v_af_id);

  INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
  VALUES
    (8811, v_a1, '{"slug":"t4c51-a1","display_name":"Test A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{"small":"Clue 1","detailed":null,"first_letter":"T"}'::jsonb),
    (8811, v_a2, '{"slug":"t4c51-a2","display_name":"Test A2","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb),
    (8811, v_a_af, '{"slug":"t4c51-af","display_name":"Test AF","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["alien-force"]}'::jsonb, '{}'::jsonb);

  INSERT INTO private.alien_hints (alien_id, hint_type, content, is_enabled)
  VALUES (v_a1, 'small', 'Clue 1', true) RETURNING id INTO v_hint_a1;

  INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
  VALUES (v_classic_id, '2098-07-01', v_a1, 8811, v_rule_v1, true) RETURNING id INTO v_dc_pub;

  -- Create core sessions
  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u1, false, v_classic_id, 'daily', v_dc_pub, v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_reg_daily;

  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_g1, true, v_classic_id, 'daily', v_dc_pub, v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_guest_daily;

  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_g1, true, v_classic_id, 'unlimited', v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_guest_win;

  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_g1, true, v_classic_id, 'unlimited', v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_guest_active;

  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u1, false, v_classic_id, 'unlimited', v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_unlim_1;

  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u1, false, v_master_id, 'unlimited', v_a1, v_rule_v1, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_unlim_active;

  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u2, false, v_classic_id, 'unlimited', v_a1, v_rule_dis, 8811, v_t0, v_t0)
  RETURNING id INTO v_s_disabled_hint;

  -- [A] Strict ownership transition rejections
  BEGIN
    UPDATE private.game_sessions SET guest_session_id = v_g3 WHERE id = v_s_guest_daily;
    RAISE EXCEPTION 'Expected Guest A -> Guest B to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    UPDATE private.game_sessions SET user_id = NULL, guest_session_id = v_g3, is_guest_origin = true WHERE id = v_s_reg_daily;
    RAISE EXCEPTION 'Expected Registered -> Guest to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Unverified guest conversion rejected
  BEGIN
    UPDATE private.game_sessions SET user_id = v_u2, guest_session_id = NULL WHERE id = v_s_guest_daily;
    RAISE EXCEPTION 'Expected unverified guest conversion to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- New registered session claiming is_guest_origin=true rejected
  BEGIN
    INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version)
    VALUES (v_u2, true, v_classic_id, 'unlimited', v_a1, v_rule_v1, 8811);
    RAISE EXCEPTION 'Expected registered session with is_guest_origin=true to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Anonymized active session rejected
  BEGIN
    UPDATE private.game_sessions SET user_id = NULL, is_anonymized = true WHERE id = v_s_unlim_active;
    RAISE EXCEPTION 'Expected active anonymized session to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  RAISE NOTICE 'PASS [A]: Strict ownership transition matrix verified';

  -- [C] Guesses hardening
  -- Valid wrong guess (a2 in classic) & valid winning guess (a1 in classic)
  INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot, idempotency_key)
  VALUES (v_s_reg_daily, v_a2, 1, false, '{}'::jsonb, '{}'::jsonb, v_idem);

  -- Contradictory is_correct rejected
  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_unlim_1, v_a2, 1, true, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected incorrect alien marked true to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_unlim_1, v_a1, 1, false, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected correct alien marked false to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Absent from pinned dataset rejected
  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_unlim_1, v_a_unpub, 1, false, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected guess absent from pinned dataset to fail';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  -- Outside eligible collection rejected (v_a_af is in alien-force, not classic)
  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_unlim_1, v_a_af, 1, false, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected guess outside collection to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Exceeding pinned max_guesses (10) rejected
  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_unlim_1, v_a1, 11, true, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected attempt_number > max_guesses to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Valid Master Control guess using primary-collection alien
  INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
  VALUES (v_s_unlim_active, v_a_af, 1, false, '{}'::jsonb, '{}'::jsonb);

  INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
  VALUES (v_s_reg_daily, v_a1, 2, true, '{}'::jsonb, '{}'::jsonb);

  RAISE NOTICE 'PASS [C]: Guess active/eligibility/dataset/is_correct/max_guesses checks verified';

  -- [D] Hints hardening
  INSERT INTO private.game_hint_usage (session_id, hint_id, hint_type) VALUES (v_s_reg_daily, v_hint_a1, 'small');

  -- Missing snapshot hint (silhouette not in hints_snapshot) rejected
  BEGIN
    INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES (v_s_reg_daily, 'silhouette');
    RAISE EXCEPTION 'Expected missing snapshot hint to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- JSON-null snapshot hint (detailed: null) rejected
  BEGIN
    INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES (v_s_reg_daily, 'detailed');
    RAISE EXCEPTION 'Expected JSON-null snapshot hint to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Disabled rule hint (first_letter disabled in v_rule_dis) rejected
  BEGIN
    INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES (v_s_disabled_hint, 'first_letter');
    RAISE EXCEPTION 'Expected rule-disabled hint to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Editorial deletion preserves usage record & clears provenance
  DELETE FROM private.alien_hints WHERE id = v_hint_a1;
  IF NOT EXISTS (SELECT 1 FROM private.game_hint_usage WHERE session_id = v_s_reg_daily AND hint_type = 'small' AND hint_id IS NULL) THEN
    RAISE EXCEPTION 'Expected hint usage preserved with NULL hint_id after editorial delete';
  END IF;

  RAISE NOTICE 'PASS [D]: Hint snapshot/rule/provenance hardening verified';

  -- [F] Lifecycle hardening
  -- Zero-guess victory/loss rejected
  BEGIN
    UPDATE private.game_sessions SET status = 'won', guess_count = 0, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 1000 WHERE id = v_s_unlim_1;
    RAISE EXCEPTION 'Expected zero-guess win to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Decreasing guess_count rejected
  UPDATE private.game_sessions SET guess_count = 2, last_activity_at = v_t1 WHERE id = v_s_reg_daily;
  BEGIN
    UPDATE private.game_sessions SET guess_count = 1 WHERE id = v_s_reg_daily;
    RAISE EXCEPTION 'Expected decreasing guess_count to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Backward last_activity_at rejected
  BEGIN
    UPDATE private.game_sessions SET last_activity_at = v_t0 WHERE id = v_s_reg_daily;
    RAISE EXCEPTION 'Expected backward last_activity_at to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Excessive guess_count > max_guesses rejected
  BEGIN
    UPDATE private.game_sessions SET guess_count = 11 WHERE id = v_s_reg_daily;
    RAISE EXCEPTION 'Expected guess_count > max_guesses to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Complete sessions
  UPDATE private.game_sessions SET status = 'won', guess_count = 2, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 300000 WHERE id = v_s_reg_daily;
  UPDATE private.game_sessions SET status = 'lost', guess_count = 10, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 300000 WHERE id = v_s_guest_daily;
  UPDATE private.game_sessions SET status = 'won', guess_count = 1, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 300000 WHERE id = v_s_guest_win;

  -- Guess & hint after terminal session rejected
  BEGIN
    INSERT INTO private.game_guesses (session_id, guessed_alien_id, attempt_number, is_correct, comparison_snapshot, response_snapshot)
    VALUES (v_s_reg_daily, v_a1, 3, true, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'Expected guess on won session to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  BEGIN
    INSERT INTO private.game_hint_usage (session_id, hint_type) VALUES (v_s_reg_daily, 'first_letter');
    RAISE EXCEPTION 'Expected hint on won session to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  RAISE NOTICE 'PASS [F]: Lifecycle counters, zero-guess terminal, and post-terminal rejections verified';

  -- [E] Result consistency & eligibility protection
  -- Wrong hints_revealed count (0 instead of 1) rejected
  BEGIN
    INSERT INTO private.game_results (
      session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global,
      collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed,
      elapsed_ms, final_score, rule_version, completed_at
    )
    VALUES (v_s_reg_daily, v_u1, false, false, true, v_classic_id, 'daily', '2098-07-01', true, 2, 0, 300000, 930, v_rule_v1, v_t1);
    RAISE EXCEPTION 'Expected mismatched hints_revealed to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  INSERT INTO private.game_results (
    session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global,
    collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed,
    elapsed_ms, final_score, rule_version, completed_at
  )
  VALUES (v_s_reg_daily, v_u1, false, false, true, v_classic_id, 'daily', '2098-07-01', true, 2, 1, 300000, 880, v_rule_v1, v_t1)
  RETURNING id INTO v_r_reg;

  INSERT INTO private.game_results (
    session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global,
    collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed,
    elapsed_ms, final_score, rule_version, completed_at
  )
  VALUES (v_s_guest_daily, NULL, false, true, false, v_classic_id, 'daily', '2098-07-01', false, 10, 0, 300000, 0, v_rule_v1, v_t1)
  RETURNING id INTO v_r_guest_loss;

  INSERT INTO private.game_results (
    session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global,
    collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed,
    elapsed_ms, final_score, rule_version, completed_at
  )
  VALUES (v_s_guest_win, NULL, false, true, false, v_classic_id, 'unlimited', NULL, true, 1, 0, 300000, 1250, v_rule_v1, v_t1)
  RETURNING id INTO v_r_guest_win;

  -- Unauthorized global eligibility promotion rejected
  BEGIN
    UPDATE private.game_results SET is_eligible_for_global = true WHERE id = v_r_guest_win;
    RAISE EXCEPTION 'Expected promoting result to global eligibility to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Independent result reassignment to unrelated user rejected
  BEGIN
    UPDATE private.game_results SET user_id = v_u2 WHERE id = v_r_guest_win;
    RAISE EXCEPTION 'Expected unverified result reassignment to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  RAISE NOTICE 'PASS [E]: Result hints_revealed match, eligibility promotion block, and reassignment block verified';

  -- [B] Verified guest conversion + guest deletion anonymizing BOTH sessions AND results
  UPDATE private.guest_sessions SET converted_user_id = v_u2 WHERE id = v_g2;
  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version)
  VALUES (v_g2, true, v_classic_id, 'unlimited', v_a1, v_rule_v1, 8811)
  RETURNING id INTO v_s_guest_conv;
  UPDATE private.game_sessions SET user_id = v_u2, guest_session_id = NULL WHERE id = v_s_guest_conv;

  -- Converted registered session back to guest rejected
  BEGIN
    UPDATE private.game_sessions SET user_id = NULL, guest_session_id = v_g2 WHERE id = v_s_guest_conv;
    RAISE EXCEPTION 'Expected converted registered -> guest to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Deleting converted guest v_g2 leaves v_s_guest_conv untouched
  DELETE FROM private.guest_sessions WHERE id = v_g2;
  IF NOT EXISTS (SELECT 1 FROM private.game_sessions WHERE id = v_s_guest_conv AND user_id = v_u2 AND is_anonymized = false AND is_guest_origin = true) THEN
    RAISE EXCEPTION 'Converted session was wrongly modified on guest delete!';
  END IF;

  -- Deleting guest v_g1 expires active session AND anonymizes ALL sessions AND results!
  DELETE FROM private.guest_sessions WHERE id = v_g1;
  IF NOT EXISTS (SELECT 1 FROM private.game_sessions WHERE id = v_s_guest_active AND status = 'expired' AND guest_session_id IS NULL AND is_anonymized = true) THEN
    RAISE EXCEPTION 'Active guest session was not expired & anonymized!';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.game_results WHERE id = v_r_guest_loss AND user_id IS NULL AND is_anonymized = true AND is_eligible_for_global = false AND is_guest_origin = true AND final_score = 0) THEN
    RAISE EXCEPTION 'Guest lost result was not anonymized!';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.game_results WHERE id = v_r_guest_win AND user_id IS NULL AND is_anonymized = true AND is_eligible_for_global = false AND is_guest_origin = true AND final_score = 1250) THEN
    RAISE EXCEPTION 'Guest winning result was not anonymized!';
  END IF;

  -- Deleting registered user v_u1 cascades profile, expires active session, anonymizes & de-lists results
  DELETE FROM auth.users WHERE id = v_u1;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE id = v_u1) THEN
    RAISE EXCEPTION 'Expected profile cascade on auth.users delete';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.game_results WHERE id = v_r_reg AND user_id IS NULL AND is_anonymized = true AND is_eligible_for_global = false AND final_score = 880) THEN
    RAISE EXCEPTION 'Registered result was not anonymized & de-listed!';
  END IF;

  RAISE NOTICE 'PASS [B/G]: Verified conversion, guest BOTH session+result anonymization, and user anonymization verified';
END;
$$;

ROLLBACK;
