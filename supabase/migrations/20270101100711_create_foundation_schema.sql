-- Phase 4C.2 — Migration 1: Foundation private schema and reusable trigger helper
--
-- Deferred: The restricted `omniguess_definer` role is deferred until Phase 4C.3/4D
-- when SECURITY DEFINER RPC functions are introduced, keeping this migration minimal
-- and avoiding unnecessary role privileges before any RPC requires them.
--
-- Extensions: `gen_random_uuid()` is built into PostgreSQL 17 and `pgcrypto` is already
-- installed in the local Supabase stack; no additional extensions are enabled here.

CREATE SCHEMA IF NOT EXISTS private;

REVOKE ALL ON SCHEMA private FROM PUBLIC;
REVOKE ALL ON SCHEMA private FROM anon;
REVOKE ALL ON SCHEMA private FROM authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
  REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
  REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
  REVOKE ALL ON FUNCTIONS FROM PUBLIC, anon, authenticated;

-- Reusable internal trigger function maintaining `updated_at` in UTC.
CREATE OR REPLACE FUNCTION private.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.set_updated_at() FROM PUBLIC, anon, authenticated;
