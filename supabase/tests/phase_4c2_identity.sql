-- Phase 4C.2 Database Verification Tests
-- Runs inside a single transaction and rolls back all fixtures cleanly.

\set ON_ERROR_STOP on

BEGIN;

-- 1. Schema & object existence
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.schemata WHERE schema_name = 'private') THEN
    RAISE EXCEPTION 'FAIL: private schema missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'profiles') THEN
    RAISE EXCEPTION 'FAIL: public.profiles missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'private' AND table_name = 'guest_sessions') THEN
    RAISE EXCEPTION 'FAIL: private.guest_sessions missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'profiles' AND c.relrowsecurity = true) THEN
    RAISE EXCEPTION 'FAIL: RLS not enabled on public.profiles';
  END IF;
  RAISE NOTICE 'PASS: Schema, tables, and RLS status verified';
END $$;

-- 2. Function privilege verification
DO $$
BEGIN
  IF has_function_privilege('anon', 'private.set_updated_at()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'private.set_updated_at()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: client roles should not execute private.set_updated_at()';
  END IF;
  IF has_schema_privilege('anon', 'private', 'USAGE')
     OR has_schema_privilege('authenticated', 'private', 'USAGE') THEN
    RAISE EXCEPTION 'FAIL: client roles should not have USAGE on private schema';
  END IF;
  IF has_table_privilege('anon', 'private.guest_sessions', 'SELECT')
     OR has_table_privilege('authenticated', 'private.guest_sessions', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: client roles should not access private.guest_sessions';
  END IF;
  IF has_table_privilege('anon', 'public.profiles', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: anon should not have SELECT on public.profiles';
  END IF;
  RAISE NOTICE 'PASS: Schema, function, and table privileges verified';
END $$;

-- 3. Insert isolated auth fixtures (rolled back at end)
INSERT INTO auth.users (id, instance_id, aud, role, email, created_at, updated_at)
VALUES
  ('00000000-0000-4000-8000-0000000000a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'test-a@example.invalid', now(), now()),
  ('00000000-0000-4000-8000-0000000000b2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'test-b@example.invalid', now(), now());

INSERT INTO public.profiles (id, username, created_at, updated_at)
VALUES
  ('00000000-0000-4000-8000-0000000000a1', 'BenTennyson', now() - interval '1 hour', now() - interval '1 hour'),
  ('00000000-0000-4000-8000-0000000000b2', 'GwenTennyson', now() - interval '1 hour', now() - interval '1 hour');

-- 4. Profile constraints: case-insensitive uniqueness, length, whitespace
DO $$
BEGIN
  -- Case-insensitive duplicate
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES (gen_random_uuid(), 'bentennyson');
    RAISE EXCEPTION 'FAIL: case-insensitive duplicate username allowed';
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS: case-insensitive duplicate username rejected';
  END;

  -- Too short (< 3)
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', 'ab');
    RAISE EXCEPTION 'FAIL: short username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: short username (<3) rejected';
  END;

  -- Too long (> 24)
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', repeat('x', 25));
    RAISE EXCEPTION 'FAIL: long username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: long username (>24) rejected';
  END;

  -- Whitespace-only
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', '   ');
    RAISE EXCEPTION 'FAIL: whitespace-only username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: whitespace-only username rejected';
  END;

  -- Untrimmed
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', ' Ben ');
    RAISE EXCEPTION 'FAIL: untrimmed username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: untrimmed username rejected';
  END;

  -- Tab-only
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'\t\t\t');
    RAISE EXCEPTION 'FAIL: tab-only username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: tab-only username rejected';
  END;

  -- Newline-only
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'\n\n\n');
    RAISE EXCEPTION 'FAIL: newline-only username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: newline-only username rejected';
  END;

  -- Leading/trailing tab or newline
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'\tBenTen');
    RAISE EXCEPTION 'FAIL: leading tab username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: leading tab username rejected';
  END;

  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'BenTen\n');
    RAISE EXCEPTION 'FAIL: trailing newline username allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: trailing newline username rejected';
  END;

  -- Embedded control character (newline / tab / DEL)
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'Ben\nTen');
    RAISE EXCEPTION 'FAIL: embedded newline control char allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: embedded newline control char rejected';
  END;

  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'Ben\tTen');
    RAISE EXCEPTION 'FAIL: embedded tab control char allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: embedded tab control char rejected';
  END;

  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', E'Ben\x7FTen');
    RAISE EXCEPTION 'FAIL: embedded DEL control char allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: embedded DEL control char rejected';
  END;

  -- Valid ordinary internal space accepted
  UPDATE public.profiles
  SET username = 'Ben Tennyson'
  WHERE id = '00000000-0000-4000-8000-0000000000a1';
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = '00000000-0000-4000-8000-0000000000a1' AND username = 'Ben Tennyson'
  ) THEN
    RAISE EXCEPTION 'FAIL: valid internal space username rejected';
  END IF;
  RAISE NOTICE 'PASS: valid internal space username accepted';

  -- Reset updated_at to past before the authenticated update trigger test (now() is constant in a tx).
  ALTER TABLE public.profiles DISABLE TRIGGER profiles_set_updated_at;
  UPDATE public.profiles
  SET updated_at = now() - interval '1 hour'
  WHERE id = '00000000-0000-4000-8000-0000000000a1';
  ALTER TABLE public.profiles ENABLE TRIGGER profiles_set_updated_at;
END $$;

-- 5. Guest session constraints
DO $$
DECLARE
  valid_hash text := repeat('a', 64);
  valid_hash_2 text := repeat('b', 64);
BEGIN
  INSERT INTO private.guest_sessions (token_hash) VALUES (valid_hash);

  -- Duplicate token_hash
  BEGIN
    INSERT INTO private.guest_sessions (token_hash) VALUES (valid_hash);
    RAISE EXCEPTION 'FAIL: duplicate token_hash allowed';
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS: duplicate token_hash rejected';
  END;

  -- Invalid digest format
  BEGIN
    INSERT INTO private.guest_sessions (token_hash) VALUES ('not-a-sha256-hex');
    RAISE EXCEPTION 'FAIL: invalid token_hash allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: invalid token_hash format rejected';
  END;

  -- last_seen_at before created_at
  BEGIN
    INSERT INTO private.guest_sessions (token_hash, created_at, last_seen_at, expires_at)
    VALUES (valid_hash_2, now(), now() - interval '1 hour', now() + interval '30 days');
    RAISE EXCEPTION 'FAIL: last_seen_at < created_at allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: last_seen_at < created_at rejected';
  END;

  -- expires_at <= created_at
  BEGIN
    INSERT INTO private.guest_sessions (token_hash, created_at, last_seen_at, expires_at)
    VALUES (valid_hash_2, now(), now(), now() - interval '1 second');
    RAISE EXCEPTION 'FAIL: expires_at <= created_at allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: expires_at <= created_at rejected';
  END;

  -- expires_at <= last_seen_at
  BEGIN
    INSERT INTO private.guest_sessions (token_hash, created_at, last_seen_at, expires_at)
    VALUES (valid_hash_2, now() - interval '2 days', now(), now() - interval '1 day');
    RAISE EXCEPTION 'FAIL: expires_at <= last_seen_at allowed';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: expires_at <= last_seen_at rejected';
  END;
END $$;

-- 6. Role simulation: anon denied
SET LOCAL ROLE anon;
DO $$
BEGIN
  BEGIN
    PERFORM 1 FROM public.profiles;
    RAISE EXCEPTION 'FAIL: anon read public.profiles';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: anon denied SELECT on public.profiles';
  END;

  BEGIN
    PERFORM 1 FROM private.guest_sessions;
    RAISE EXCEPTION 'FAIL: anon read private.guest_sessions';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: anon denied SELECT on private.guest_sessions';
  END;
END $$;
RESET ROLE;

-- 7. Role simulation: authenticated as User A
SET LOCAL ROLE authenticated;
SET LOCAL "request.jwt.claims" = '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}';

DO $$
DECLARE
  seen_count int;
  updated_count int;
  before_ts timestamptz;
  after_ts timestamptz;
BEGIN
  -- Own profile visible; ID matches authenticated user; other profile hidden
  SELECT count(*) INTO seen_count FROM public.profiles;
  IF seen_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: authenticated user expected 1 visible profile, got %', seen_count;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = '00000000-0000-4000-8000-0000000000a1') THEN
    RAISE EXCEPTION 'FAIL: visible profile id does not match authenticated user';
  END IF;
  RAISE NOTICE 'PASS: authenticated user sees only own matching profile';

  -- Cannot update another user's profile
  UPDATE public.profiles SET username = 'Hijacked' WHERE id = '00000000-0000-4000-8000-0000000000b2';
  GET DIAGNOSTICS updated_count = ROW_COUNT;
  IF updated_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: authenticated user updated another profile';
  END IF;
  RAISE NOTICE 'PASS: authenticated user cannot update other profile';

  -- Can update permitted own fields: exactly 1 row updated, values match, updated_at advances
  SELECT updated_at INTO before_ts FROM public.profiles WHERE id = '00000000-0000-4000-8000-0000000000a1';
  UPDATE public.profiles SET username = 'Ben 10 Prime', avatar_url = 'https://example.invalid/a.png'
  WHERE id = '00000000-0000-4000-8000-0000000000a1';
  GET DIAGNOSTICS updated_count = ROW_COUNT;
  IF updated_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: expected exactly 1 updated row, got %', updated_count;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = '00000000-0000-4000-8000-0000000000a1'
      AND username = 'Ben 10 Prime'
      AND avatar_url = 'https://example.invalid/a.png'
  ) THEN
    RAISE EXCEPTION 'FAIL: updated username/avatar values do not match expected';
  END IF;
  SELECT updated_at INTO after_ts FROM public.profiles WHERE id = '00000000-0000-4000-8000-0000000000a1';
  IF after_ts IS NULL OR before_ts IS NULL OR after_ts <= before_ts THEN
    RAISE EXCEPTION 'FAIL: updated_at trigger did not advance timestamp';
  END IF;
  RAISE NOTICE 'PASS: exactly 1 own row updated, values matched, updated_at non-null and advanced';

  -- Cannot update protected columns (id, created_at, updated_at)
  BEGIN
    UPDATE public.profiles SET id = '00000000-0000-4000-8000-0000000000b2' WHERE id = '00000000-0000-4000-8000-0000000000a1';
    RAISE EXCEPTION 'FAIL: authenticated updated protected column id';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: protected column id denied';
  END;

  BEGIN
    UPDATE public.profiles SET created_at = now() - interval '10 days' WHERE id = '00000000-0000-4000-8000-0000000000a1';
    RAISE EXCEPTION 'FAIL: authenticated updated protected column created_at';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: protected column created_at denied';
  END;

  BEGIN
    UPDATE public.profiles SET updated_at = now() - interval '10 days' WHERE id = '00000000-0000-4000-8000-0000000000a1';
    RAISE EXCEPTION 'FAIL: authenticated updated protected column updated_at';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: protected column updated_at denied';
  END;

  -- Cannot insert or delete profiles directly
  BEGIN
    INSERT INTO public.profiles (id, username) VALUES ('00000000-0000-4000-8000-0000000000a1', 'Spoofed');
    RAISE EXCEPTION 'FAIL: authenticated inserted profile directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct INSERT denied';
  END;

  BEGIN
    DELETE FROM public.profiles WHERE id = '00000000-0000-4000-8000-0000000000a1';
    RAISE EXCEPTION 'FAIL: authenticated deleted profile directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct DELETE denied';
  END;

  -- Cannot access private.guest_sessions
  BEGIN
    PERFORM 1 FROM private.guest_sessions;
    RAISE EXCEPTION 'FAIL: authenticated read private.guest_sessions';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: authenticated denied private.guest_sessions';
  END;
END $$;

ROLLBACK;
