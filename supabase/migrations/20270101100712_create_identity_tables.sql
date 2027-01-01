-- Phase 4C.2 — Migration 2: Identity tables (`public.profiles` & `private.guest_sessions`)
--
-- Deferred to future migrations:
-- - `public.user_preferences` (Phase 11 authenticated preference sync)
-- - `public.collections`, `public.aliens`, catalog & junction tables (Phase 4C.3)
-- - `private.game_sessions`, `private.game_guesses`, `private.game_results` (Phase 4C.4)
-- - Account anonymization triggers depending on gameplay tables (Phase 4C.4)
-- - Gameplay RPCs, leaderboard views, and automatic auth.users signup triggers

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  username text NOT NULL,
  avatar_url text,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT profiles_username_not_blank CHECK (pg_catalog.btrim(username) <> ''),
  CONSTRAINT profiles_username_trimmed CHECK (username = pg_catalog.btrim(username)),
  CONSTRAINT profiles_username_length CHECK (pg_catalog.char_length(username) BETWEEN 3 AND 24)
);

-- Single case-insensitive unique index (avoids redundant case-sensitive unique constraint).
CREATE UNIQUE INDEX profiles_username_lower_uidx
  ON public.profiles (pg_catalog.lower(username));

CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION private.set_updated_at();

-- Enable RLS and apply explicit least-privilege grants in the same migration.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.profiles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.profiles TO authenticated;
GRANT UPDATE (username, avatar_url) ON TABLE public.profiles TO authenticated;

CREATE POLICY profiles_select_own
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (auth.uid() = id);

CREATE POLICY profiles_update_own
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Custom server-issued anonymous guest sessions (never exposed via PostgREST).
CREATE TABLE private.guest_sessions (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  token_hash text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  last_seen_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  expires_at timestamptz NOT NULL DEFAULT (pg_catalog.now() + interval '30 days'),
  converted_user_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  CONSTRAINT guest_sessions_token_hash_unique UNIQUE (token_hash),
  CONSTRAINT guest_sessions_token_hash_sha256 CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  CONSTRAINT guest_sessions_last_seen_after_created CHECK (last_seen_at >= created_at),
  CONSTRAINT guest_sessions_expires_after_created CHECK (expires_at > created_at),
  CONSTRAINT guest_sessions_expires_after_last_seen CHECK (expires_at > last_seen_at)
);

CREATE INDEX guest_sessions_expires_at_idx
  ON private.guest_sessions (expires_at);

REVOKE ALL ON TABLE private.guest_sessions FROM PUBLIC, anon, authenticated;
