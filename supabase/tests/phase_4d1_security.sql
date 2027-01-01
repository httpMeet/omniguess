\set ON_ERROR_STOP on

-- Phase 4D.1 — Comprehensive Database Security, Effective Permissions & RLS Audit Test
--
-- Covers ALL 21 application tables (11 public, 10 private), ALL 23 application functions,
-- omniguess_definer effective grants, and result-to-session ownership synchronization.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. All 21 application tables: RLS enabled & strict privilege matrix
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tbl text;
  v_role text;
  v_rls boolean;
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
  v_private_tables text[] := ARRAY[
    'private.guest_sessions',
    'private.game_rule_versions',
    'private.alien_hints',
    'private.alien_dataset_revisions',
    'private.daily_challenge_batches',
    'private.daily_challenges',
    'private.game_sessions',
    'private.game_guesses',
    'private.game_hint_usage',
    'private.game_results'
  ];
BEGIN
  -- Schema-level isolation
  IF pg_catalog.has_schema_privilege('anon', 'private', 'USAGE')
    OR pg_catalog.has_schema_privilege('authenticated', 'private', 'USAGE')
    OR pg_catalog.has_schema_privilege('public', 'private', 'USAGE')
    OR pg_catalog.has_schema_privilege('anon', 'private', 'CREATE')
    OR pg_catalog.has_schema_privilege('authenticated', 'private', 'CREATE') THEN
    RAISE EXCEPTION 'Unexpected client privilege on schema private';
  END IF;

  -- Verify all 11 public tables
  FOREACH v_tbl IN ARRAY v_public_tables LOOP
    SELECT c.relrowsecurity INTO v_rls FROM pg_catalog.pg_class c WHERE c.oid = pg_catalog.to_regclass(v_tbl);
    IF v_rls IS NOT TRUE THEN RAISE EXCEPTION 'RLS disabled on %', v_tbl; END IF;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
      IF pg_catalog.has_table_privilege(v_role, v_tbl, 'INSERT')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'DELETE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'TRUNCATE') THEN
        RAISE EXCEPTION 'Unexpected INSERT/DELETE/TRUNCATE for % on %', v_role, v_tbl;
      END IF;
      IF v_tbl <> 'public.profiles' AND pg_catalog.has_table_privilege(v_role, v_tbl, 'UPDATE') THEN
        RAISE EXCEPTION 'Unexpected UPDATE for % on catalog table %', v_role, v_tbl;
      END IF;
    END LOOP;
  END LOOP;

  -- Verify anon has zero access to public.profiles
  IF pg_catalog.has_table_privilege('anon', 'public.profiles', 'SELECT')
    OR pg_catalog.has_table_privilege('anon', 'public.profiles', 'UPDATE') THEN
    RAISE EXCEPTION 'anon must not have direct access to public.profiles';
  END IF;

  -- Verify authenticated can update ONLY username & avatar_url on public.profiles
  IF pg_catalog.has_column_privilege('authenticated', 'public.profiles', 'id', 'UPDATE')
    OR pg_catalog.has_column_privilege('authenticated', 'public.profiles', 'created_at', 'UPDATE')
    OR pg_catalog.has_column_privilege('authenticated', 'public.profiles', 'updated_at', 'UPDATE')
    OR NOT pg_catalog.has_column_privilege('authenticated', 'public.profiles', 'username', 'UPDATE')
    OR NOT pg_catalog.has_column_privilege('authenticated', 'public.profiles', 'avatar_url', 'UPDATE') THEN
    RAISE EXCEPTION 'public.profiles column-level UPDATE grants mismatch';
  END IF;

  -- Verify restricted editorial metadata excluded from public.aliens
  IF pg_catalog.has_column_privilege('anon', 'public.aliens', 'metadata', 'SELECT')
    OR pg_catalog.has_column_privilege('authenticated', 'public.aliens', 'metadata', 'SELECT') THEN
    RAISE EXCEPTION 'public.aliens.metadata must not be selectable by clients';
  END IF;

  -- Verify all 10 private tables have RLS enabled & zero client privileges
  FOREACH v_tbl IN ARRAY v_private_tables LOOP
    SELECT c.relrowsecurity INTO v_rls FROM pg_catalog.pg_class c WHERE c.oid = pg_catalog.to_regclass(v_tbl);
    IF v_rls IS NOT TRUE THEN RAISE EXCEPTION 'RLS disabled on private table %', v_tbl; END IF;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
      IF pg_catalog.has_table_privilege(v_role, v_tbl, 'SELECT')
        OR pg_catalog.has_any_column_privilege(v_role, v_tbl, 'SELECT')
        OR pg_catalog.has_any_column_privilege(v_role, v_tbl, 'INSERT')
        OR pg_catalog.has_any_column_privilege(v_role, v_tbl, 'UPDATE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'INSERT')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'UPDATE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'DELETE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'TRUNCATE')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'REFERENCES')
        OR pg_catalog.has_table_privilege(v_role, v_tbl, 'TRIGGER') THEN
        RAISE EXCEPTION 'Unexpected table/column privilege for % on private table %', v_role, v_tbl;
      END IF;
    END LOOP;
  END LOOP;

  RAISE NOTICE 'PASS [1]: 21/21 tables RLS-enabled; public & private schema privilege matrix verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. All application-owned functions: empty search_path & no client EXECUTE
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_rec record;
  v_fn_count integer := 0;
BEGIN
  FOR v_rec IN
    SELECT p.oid, n.nspname, p.proname, p.prosecdef, p.proconfig
    FROM pg_catalog.pg_proc AS p
    INNER JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
    WHERE n.nspname IN ('public', 'private')
  LOOP
    v_fn_count := v_fn_count + 1;
    IF pg_catalog.has_function_privilege('public', v_rec.oid, 'EXECUTE')
      OR pg_catalog.has_function_privilege('anon', v_rec.oid, 'EXECUTE')
      OR pg_catalog.has_function_privilege('authenticated', v_rec.oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Client/PUBLIC EXECUTE privilege found on %.%', v_rec.nspname, v_rec.proname;
    END IF;
    IF v_rec.proconfig IS NULL OR NOT ('search_path=""' = ANY (v_rec.proconfig)) THEN
      RAISE EXCEPTION 'Missing empty search_path on %.%', v_rec.nspname, v_rec.proname;
    END IF;
    IF v_rec.prosecdef AND v_rec.proname NOT IN (
      'trg_anonymize_deleted_user',
      'trg_anonymize_deleted_guest',
      'create_guest_session',
      'resolve_guest_session',
      'renew_guest_session',
      'revoke_guest_session',
      'convert_guest_session_to_user'
    ) THEN
      RAISE EXCEPTION 'Unexpected SECURITY DEFINER function %.%', v_rec.nspname, v_rec.proname;
    END IF;
  END LOOP;

  RAISE NOTICE 'PASS [2]: % application functions verified (empty search_path, zero client/PUBLIC EXECUTE)', v_fn_count;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. omniguess_definer least-privilege verification
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_super boolean;
  v_bypass boolean;
  v_canlogin boolean;
  v_createdb boolean;
  v_createrole boolean;
  v_repl boolean;
BEGIN
  SELECT rolsuper, rolbypassrls, rolcanlogin, rolcreatedb, rolcreaterole, rolreplication
  INTO v_super, v_bypass, v_canlogin, v_createdb, v_createrole, v_repl
  FROM pg_catalog.pg_roles WHERE rolname = 'omniguess_definer';

  IF v_super OR v_bypass OR v_canlogin OR v_createdb OR v_createrole OR v_repl THEN
    RAISE EXCEPTION 'omniguess_definer has elevated role attributes';
  END IF;

  IF pg_catalog.has_schema_privilege('omniguess_definer', 'private', 'CREATE') THEN
    RAISE EXCEPTION 'omniguess_definer must not retain CREATE on schema private';
  END IF;

  -- Must NOT access sensitive unrelated tables (token_hash on guest_sessions must stay denied!)
  IF pg_catalog.has_column_privilege('omniguess_definer', 'private.guest_sessions', 'token_hash', 'SELECT')
    OR pg_catalog.has_table_privilege('omniguess_definer', 'private.daily_challenges', 'SELECT')
    OR pg_catalog.has_table_privilege('omniguess_definer', 'private.alien_hints', 'SELECT')
    OR pg_catalog.has_table_privilege('omniguess_definer', 'private.alien_dataset_revisions', 'SELECT')
    OR pg_catalog.has_column_privilege('omniguess_definer', 'public.aliens', 'metadata', 'SELECT') THEN
    RAISE EXCEPTION 'omniguess_definer has excessive access to sensitive tables';
  END IF;

  -- Client roles must NOT be members of omniguess_definer
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members am
    JOIN pg_catalog.pg_roles r ON r.oid = am.roleid
    JOIN pg_catalog.pg_roles m ON m.oid = am.member
    WHERE r.rolname = 'omniguess_definer' AND m.rolname IN ('anon', 'authenticated', 'public')
  ) THEN
    RAISE EXCEPTION 'Client role is unexpectedly a member of omniguess_definer';
  END IF;

  -- Two-way exact approved SELECT & UPDATE column allowlist for omniguess_definer
  IF EXISTS (
    WITH approved (grant_key) AS (
      SELECT unnest(ARRAY[
        'private.game_results:SELECT:id',
        'private.game_results:SELECT:is_anonymized',
        'private.game_results:SELECT:is_eligible_for_global',
        'private.game_results:SELECT:session_id',
        'private.game_results:SELECT:user_id',
        'private.game_results:UPDATE:is_anonymized',
        'private.game_results:UPDATE:is_eligible_for_global',
        'private.game_results:UPDATE:user_id',
        'private.game_rule_versions:SELECT:max_guesses',
        'private.game_rule_versions:SELECT:version',
        'private.game_sessions:SELECT:completed_at',
        'private.game_sessions:SELECT:elapsed_ms',
        'private.game_sessions:SELECT:guest_session_id',
        'private.game_sessions:SELECT:id',
        'private.game_sessions:SELECT:is_anonymized',
        'private.game_sessions:SELECT:last_activity_at',
        'private.game_sessions:SELECT:started_at',
        'private.game_sessions:SELECT:status',
        'private.game_sessions:SELECT:user_id',
        'private.game_sessions:UPDATE:completed_at',
        'private.game_sessions:UPDATE:elapsed_ms',
        'private.game_sessions:UPDATE:guest_session_id',
        'private.game_sessions:UPDATE:is_anonymized',
        'private.game_sessions:UPDATE:status',
        'private.game_sessions:UPDATE:user_id',
        'private.guest_sessions:SELECT:converted_user_id',
        'private.guest_sessions:SELECT:id',
        'private.guest_sessions:SELECT:revoked_at',
        'private.guest_sessions:UPDATE:revoked_at'
      ])
    ),
    actual (grant_key) AS (
      SELECT table_schema || '.' || table_name || ':' || privilege_type || ':' || column_name
      FROM information_schema.role_column_grants
      WHERE grantee = 'omniguess_definer'
        AND privilege_type IN ('SELECT', 'UPDATE')
    )
    (SELECT grant_key FROM actual EXCEPT SELECT grant_key FROM approved)
    UNION ALL
    (SELECT grant_key FROM approved EXCEPT SELECT grant_key FROM actual)
  ) THEN
    RAISE EXCEPTION 'omniguess_definer column grants do not match two-way approved allowlist';
  END IF;

  RAISE NOTICE 'PASS [3]: omniguess_definer least-privilege, non-membership, and two-way 29-column allowlist verified';

  -- Two-way exact approved privilege allowlist for omniguess_guest_definer
  IF EXISTS (
    WITH approved (grant_key) AS (
      SELECT unnest(ARRAY[
        'private.game_results:SELECT:id',
        'private.game_results:SELECT:is_anonymized',
        'private.game_results:SELECT:is_eligible_for_global',
        'private.game_results:SELECT:session_id',
        'private.game_results:SELECT:user_id',
        'private.game_results:UPDATE:user_id',
        'private.game_rule_versions:SELECT:max_guesses',
        'private.game_rule_versions:SELECT:version',
        'private.game_sessions:SELECT:completed_at',
        'private.game_sessions:SELECT:daily_challenge_id',
        'private.game_sessions:SELECT:dataset_version',
        'private.game_sessions:SELECT:elapsed_ms',
        'private.game_sessions:SELECT:guess_count',
        'private.game_sessions:SELECT:guest_session_id',
        'private.game_sessions:SELECT:id',
        'private.game_sessions:SELECT:is_anonymized',
        'private.game_sessions:SELECT:is_guest_origin',
        'private.game_sessions:SELECT:last_activity_at',
        'private.game_sessions:SELECT:mode',
        'private.game_sessions:SELECT:rule_version',
        'private.game_sessions:SELECT:started_at',
        'private.game_sessions:SELECT:status',
        'private.game_sessions:SELECT:target_alien_id',
        'private.game_sessions:SELECT:collection_id',
        'private.game_sessions:SELECT:user_id',
        'private.game_sessions:UPDATE:guest_session_id',
        'private.game_sessions:UPDATE:user_id',
        'private.guest_sessions:INSERT:converted_user_id',
        'private.guest_sessions:INSERT:created_at',
        'private.guest_sessions:INSERT:expires_at',
        'private.guest_sessions:INSERT:id',
        'private.guest_sessions:INSERT:last_seen_at',
        'private.guest_sessions:INSERT:revoked_at',
        'private.guest_sessions:INSERT:token_hash',
        'private.guest_sessions:SELECT:converted_user_id',
        'private.guest_sessions:SELECT:created_at',
        'private.guest_sessions:SELECT:expires_at',
        'private.guest_sessions:SELECT:id',
        'private.guest_sessions:SELECT:last_seen_at',
        'private.guest_sessions:SELECT:revoked_at',
        'private.guest_sessions:SELECT:token_hash',
        'private.guest_sessions:UPDATE:converted_user_id',
        'private.guest_sessions:UPDATE:expires_at',
        'private.guest_sessions:UPDATE:last_seen_at',
        'private.guest_sessions:UPDATE:revoked_at'
      ])
    ),
    actual (grant_key) AS (
      SELECT table_schema || '.' || table_name || ':' || privilege_type || ':' || column_name
      FROM information_schema.role_column_grants
      WHERE grantee = 'omniguess_guest_definer'
        AND privilege_type IN ('SELECT', 'INSERT', 'UPDATE')
    )
    (SELECT grant_key FROM actual EXCEPT SELECT grant_key FROM approved)
    UNION ALL
    (SELECT grant_key FROM approved EXCEPT SELECT grant_key FROM actual)
  ) THEN
    RAISE EXCEPTION 'omniguess_guest_definer column grants do not match two-way approved allowlist';
  END IF;

  IF pg_catalog.has_schema_privilege('omniguess_guest_definer', 'public', 'CREATE')
    OR pg_catalog.has_schema_privilege('omniguess_guest_definer', 'private', 'CREATE') THEN
    RAISE EXCEPTION 'omniguess_guest_definer must not retain CREATE privileges';
  END IF;

  RAISE NOTICE 'PASS [3b]: omniguess_guest_definer two-way 45-column allowlist and schema hardening verified';
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Independent out-of-sync result anonymization blocked
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_classic_id bigint;
  v_rule_v1 integer;
  v_u1 uuid := '00000000-0000-0000-0000-00000004d101';
  v_a1 bigint;
  v_dc bigint;
  v_sess uuid;
  v_res uuid;
  v_t0 timestamptz := pg_catalog.now() - interval '10 minutes';
  v_t1 timestamptz := pg_catalog.now() - interval '5 minutes';
BEGIN
  SELECT id INTO v_classic_id FROM public.collections WHERE slug = 'classic';
  SELECT version INTO v_rule_v1 FROM private.game_rule_versions WHERE is_active = true;

  INSERT INTO auth.users (id, email) VALUES (v_u1, 'd1-u1@example.invalid');
  INSERT INTO public.aliens (slug, display_name, eligibility_status) VALUES ('d1-a1', 'D1 A1', 'eligible') RETURNING id INTO v_a1;
  INSERT INTO public.alien_collections (alien_id, collection_id) VALUES (v_a1, v_classic_id);
  INSERT INTO private.alien_dataset_revisions (dataset_version, alien_id, attribute_snapshot, hints_snapshot)
  VALUES (7701, v_a1, '{"slug":"d1-a1","display_name":"D1 A1","species":null,"home_planet":null,"colors":[],"height_status":"unknown","height_cm":null,"height_max_cm":null,"arm_count":null,"can_fly":null,"abilities":[],"transformation_type":"standard","collections":["classic"]}'::jsonb, '{}'::jsonb);
  INSERT INTO private.daily_challenges (collection_id, challenge_date, target_alien_id, dataset_version, rule_version, is_published)
  VALUES (v_classic_id, '2098-08-01', v_a1, 7701, v_rule_v1, true) RETURNING id INTO v_dc;
  INSERT INTO private.game_sessions (user_id, is_guest_origin, collection_id, mode, daily_challenge_id, target_alien_id, rule_version, dataset_version, started_at, last_activity_at)
  VALUES (v_u1, false, v_classic_id, 'daily', v_dc, v_a1, v_rule_v1, 7701, v_t0, v_t0) RETURNING id INTO v_sess;
  UPDATE private.game_sessions SET status = 'won', guess_count = 1, last_activity_at = v_t1, completed_at = v_t1, elapsed_ms = 300000 WHERE id = v_sess;
  INSERT INTO private.game_results (session_id, user_id, is_anonymized, is_guest_origin, is_eligible_for_global, collection_id, mode, challenge_date, is_won, guesses_used, hints_revealed, elapsed_ms, final_score, rule_version, completed_at)
  VALUES (v_sess, v_u1, false, false, true, v_classic_id, 'daily', '2098-08-01', true, 1, 0, 300000, 1250, v_rule_v1, v_t1) RETURNING id INTO v_res;

  -- Direct out-of-sync result anonymization while session remains registered MUST fail
  BEGIN
    UPDATE private.game_results SET user_id = NULL, is_anonymized = true, is_eligible_for_global = false WHERE id = v_res;
    RAISE EXCEPTION 'Expected independent out-of-sync result anonymization to fail';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- Legitimate auth.users DELETE anonymizes session FIRST, then result cleanly
  DELETE FROM auth.users WHERE id = v_u1;
  IF NOT EXISTS (SELECT 1 FROM private.game_results WHERE id = v_res AND user_id IS NULL AND is_anonymized = true AND is_eligible_for_global = false) THEN
    RAISE EXCEPTION 'Expected legitimate user DELETE to anonymize both session and result';
  END IF;

  RAISE NOTICE 'PASS [4]: Out-of-sync result anonymization blocked; legitimate auth.users DELETE succeeded';
END;
$$;

ROLLBACK;
