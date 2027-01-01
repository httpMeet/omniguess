\set ON_ERROR_STOP on

-- Phase 4D.2B — Guest Identity RPCs, Renewal, Conversion & Retirement SQL Verification

BEGIN;

-- 1. RPC permissions: anon & authenticated denied; service_role allowed; definer role hardened
DO $$
DECLARE
  v_fn text;
  v_fns text[] := ARRAY[
    'public.create_guest_session(text)',
    'public.resolve_guest_session(text)',
    'public.renew_guest_session(text)',
    'public.revoke_guest_session(text)',
    'public.convert_guest_session_to_user(text, uuid)'
  ];
  v_super boolean;
  v_bypass boolean;
  v_login boolean;
BEGIN
  FOREACH v_fn IN ARRAY v_fns LOOP
    IF pg_catalog.has_function_privilege('public', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('anon', v_fn, 'EXECUTE')
      OR pg_catalog.has_function_privilege('authenticated', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Unexpected client/PUBLIC EXECUTE on %', v_fn;
    END IF;
    IF NOT pg_catalog.has_function_privilege('service_role', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'service_role missing EXECUTE on %', v_fn;
    END IF;
  END LOOP;

  SELECT rolsuper, rolbypassrls, rolcanlogin INTO v_super, v_bypass, v_login
  FROM pg_catalog.pg_roles WHERE rolname = 'omniguess_guest_definer';
  IF v_super OR v_bypass OR v_login THEN
    RAISE EXCEPTION 'omniguess_guest_definer must be NOLOGIN, NOSUPERUSER, NOBYPASSRLS';
  END IF;
  IF pg_catalog.has_schema_privilege('omniguess_guest_definer', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'omniguess_guest_definer must not retain CREATE on public';
  END IF;
  RAISE NOTICE 'PASS [1]: Guest RPC privileges and omniguess_guest_definer hardening verified';
END;
$$;

-- 2. Lifecycle: create, resolve (read-only), renew, expire, revoke, convert, conflict & account delete retirement
DO $$
DECLARE
  v_h1 text := pg_catalog.repeat('1', 64);
  v_h2 text := pg_catalog.repeat('2', 64);
  v_h3 text := pg_catalog.repeat('3', 64);
  v_g1 uuid;
  v_g2 uuid;
  v_g3 uuid;
  v_exp1 timestamptz;
  v_exp_after timestamptz;
  v_status text;
  v_u1 uuid := '00000000-0000-0000-0000-00000004d2b1';
  v_u2 uuid := '00000000-0000-0000-0000-00000004d2b2';
  v_classic bigint;
  v_rule_v1 integer;
  v_a1 bigint;
  v_dc bigint;
  v_sg_daily uuid;
  v_sg_unlim uuid;
  v_r_unlim uuid;
  v_xfer integer;
  v_skip integer;
  v_t0 timestamptz := pg_catalog.now() - interval '10 minutes';
  v_t1 timestamptz := pg_catalog.now() - interval '5 minutes';
BEGIN
  -- Invalid digest rejected
  BEGIN
    PERFORM * FROM public.create_guest_session('not-a-sha256');
    RAISE EXCEPTION 'Expected invalid digest to fail';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;

  -- Create & duplicate digest rejected
  SELECT guest_session_id, expires_at INTO v_g1, v_exp1 FROM public.create_guest_session(v_h1);
  BEGIN
    PERFORM * FROM public.create_guest_session(v_h1);
    RAISE EXCEPTION 'Expected duplicate token_hash to fail';
  EXCEPTION WHEN unique_violation THEN NULL; END;

  -- Read-only resolve does not renew or modify row
  SELECT status, expires_at INTO v_status, v_exp_after FROM public.resolve_guest_session(v_h1);
  IF v_status <> 'valid' OR v_exp_after <> v_exp1 THEN
    RAISE EXCEPTION 'Expected valid read-only resolution';
  END IF;

  -- Missing lookup returns missing
  SELECT status INTO v_status FROM public.resolve_guest_session(pg_catalog.repeat('9', 64));
  IF v_status <> 'missing' THEN RAISE EXCEPTION 'Expected missing status'; END IF;

  -- Sliding renewal moves expires_at forward
  UPDATE private.guest_sessions SET expires_at = pg_catalog.now() + interval '5 days', last_seen_at = created_at WHERE id = v_g1;
  SELECT status, expires_at INTO v_status, v_exp_after FROM public.renew_guest_session(v_h1);
  IF v_status <> 'valid' OR v_exp_after < pg_catalog.now() + interval '29 days' THEN
    RAISE EXCEPTION 'Expected sliding 30-day renewal';
  END IF;

  -- Expired guest cannot renew
  SELECT guest_session_id INTO v_g2 FROM public.create_guest_session(v_h2);
  UPDATE private.guest_sessions SET created_at = pg_catalog.now() - interval '40 days', last_seen_at = pg_catalog.now() - interval '35 days', expires_at = pg_catalog.now() - interval '1 day' WHERE id = v_g2;
  SELECT status INTO v_status FROM public.resolve_guest_session(v_h2);
  IF v_status <> 'expired' THEN RAISE EXCEPTION 'Expected expired status, got %', v_status; END IF;
  SELECT status INTO v_status FROM public.renew_guest_session(v_h2);
  IF v_status <> 'expired' THEN RAISE EXCEPTION 'Expected renew on expired guest to return expired'; END IF;

  -- Revoked guest rejected
  SELECT guest_session_id INTO v_g3 FROM public.create_guest_session(v_h3);
  PERFORM public.revoke_guest_session(v_h3);
  SELECT status INTO v_status FROM public.resolve_guest_session(v_h3);
  IF v_status <> 'revoked' THEN RAISE EXCEPTION 'Expected revoked status, got %', v_status; END IF;

  -- Conversion with daily conflict + completed unlimited result sync + retirement on user DELETE
  SELECT id INTO v_classic FROM public.collections WHERE slug = 'classic';
  SELECT version INTO v_rule_v1 FROM private.game_rule_versions WHERE is_active = true;
  INSERT INTO auth.users (id, email) VALUES (v_u1, 'gconv-u1@example.invalid'), (v_u2, 'gconv-u2@example.invalid');
  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('gconv-a1', 'GConv A1', 'eligible') RETURNING id INTO v_a1;
  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a1, v_classic);
  INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
  VALUES (7721, v_a1, '{"slug":"gconv-a1","display_name":"GConv A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
  INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
  VALUES (v_classic, '2098-09-01', v_a1, 7721, v_rule_v1, true) RETURNING id INTO v_dc;

  -- Existing registered daily session for v_u1 (causes conflict)
  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u1, false, v_classic, 'daily', v_dc, v_a1, v_rule_v1, 7721, v_t0, v_t0);

  -- Guest daily (conflicts!) + guest completed unlimited (transfers!)
  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_g1, true, v_classic, 'daily', v_dc, v_a1, v_rule_v1, 7721, v_t0, v_t0) RETURNING id INTO v_sg_daily;

  INSERT INTO private.game_sessions (guest_session_id, is_guest_origin, collection_id, mode, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_g1, true, v_classic, 'unlimited', v_a1, v_rule_v1, 7721, v_t0, v_t0) RETURNING id INTO v_sg_unlim;
  UPDATE private.game_sessions SET status = 'won', guess_count = 1, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 300000 WHERE id = v_sg_unlim;
  INSERT INTO private.game_results (session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global, collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed, elapsed_ms, final_score, rule_version, completed_at)
  VALUES (v_sg_unlim, NULL, false, true, false, v_classic, 'unlimited', NULL, true, 1, 0, 300000, 1250, v_rule_v1, v_t1) RETURNING id INTO v_r_unlim;

  SELECT status, transferred_sessions, skipped_conflicts
  INTO v_status, v_xfer, v_skip
  FROM public.convert_guest_session_to_user(v_h1, v_u1);

  IF v_status <> 'converted' OR v_xfer <> 1 OR v_skip <> 1 THEN
    RAISE EXCEPTION 'Unexpected conversion result: status=%, xfer=%, skip=%', v_status, v_xfer, v_skip;
  END IF;

  -- Check transferred result keeps is_guest_origin=true and is_eligible_for_global=false
  IF NOT EXISTS (
    SELECT 1 FROM private.game_results
    WHERE id = v_r_unlim AND user_id = v_u1 AND is_guest_origin = true AND is_eligible_for_global = false
  ) THEN
    RAISE EXCEPTION 'Converted result ownership or eligibility flags incorrect';
  END IF;

  -- Idempotent retry to same user returns already_converted
  SELECT status INTO v_status FROM public.convert_guest_session_to_user(v_h1, v_u1);
  IF v_status <> 'already_converted' THEN RAISE EXCEPTION 'Expected already_converted'; END IF;

  -- Converting same guest to DIFFERENT user rejected
  BEGIN
    PERFORM * FROM public.convert_guest_session_to_user(v_h1, v_u2);
    RAISE EXCEPTION 'Expected conversion to different account to fail';
  EXCEPTION WHEN check_violation THEN NULL; END;

  -- Deleting destination user PERMANENTLY retires guest credential (never reactivates!)
  DELETE FROM auth.users WHERE id = v_u1;
  SELECT status INTO v_status FROM public.resolve_guest_session(v_h1);
  IF v_status <> 'revoked' THEN
    RAISE EXCEPTION 'Expected converted guest credential to be revoked after auth.users DELETE, got %', v_status;
  END IF;

  RAISE NOTICE 'PASS [2]: Create, resolve, renew, expire, revoke, convert (conflict + result sync), idempotency, and retirement verified';
END;
$$;

ROLLBACK;
