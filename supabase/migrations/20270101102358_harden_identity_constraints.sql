-- Phase 4C.2.1 — Forward-only Identity Database Hardening
--
-- Notes:
-- - Does NOT modify previously applied migrations.
-- - Does NOT alter global postgres default privileges or Supabase-managed schemas.
-- - PostgreSQL schema-level ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
--   REVOKE ALL ON FUNCTIONS does not revoke the built-in PUBLIC execute grant on newly
--   created functions; every future internal function MUST explicitly execute
--   REVOKE ALL ON FUNCTION <fn> FROM PUBLIC, anon, authenticated inside its creation
--   migration transaction.

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_username_no_edge_whitespace
    CHECK (
      username ~ '[^[:space:]]'
      AND username !~ '^[[:space:]]'
      AND username !~ '[[:space:]]$'
    ),
  ADD CONSTRAINT profiles_username_no_control_chars
    CHECK (username !~ E'[\\x01-\\x1F\\x7F]');

-- Defense-in-depth: explicitly ensure no client/PUBLIC execute privilege on trigger helper.
REVOKE ALL ON FUNCTION private.set_updated_at() FROM PUBLIC, anon, authenticated;
