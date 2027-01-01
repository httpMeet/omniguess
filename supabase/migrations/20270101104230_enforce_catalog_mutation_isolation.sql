-- Phase 4C.3.2 — Enforce READ COMMITTED for sensitive catalog mutations
--
-- Notes:
-- - Forward-only migration; does NOT modify previously applied migrations.
-- - Rejects REPEATABLE READ and SERIALIZABLE (SQLSTATE 0A000 / feature_not_supported)
--   for cross-row catalog graph and membership mutations so stale snapshots cannot bypass
--   cycle detection or combined-collection integrity checks.
-- - Does NOT restrict SELECT queries, unrelated catalog column updates, inserts without
--   base_alien_id, profiles, guest_sessions, gameplay operations, or global isolation.

CREATE OR REPLACE FUNCTION private.prevent_alien_base_cycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_has_cycle boolean;
BEGIN
  IF NEW.base_alien_id IS NULL THEN
    RETURN NEW;
  END IF;

  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Catalog transformation base mutations require READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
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

CREATE OR REPLACE FUNCTION private.prevent_combined_collection_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_is_combined boolean;
BEGIN
  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Direct collection membership mutations require READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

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

CREATE OR REPLACE FUNCTION private.prevent_collection_combined_with_members()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
BEGIN
  IF NEW.is_combined IS NOT DISTINCT FROM OLD.is_combined THEN
    RETURN NEW;
  END IF;

  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Collection combined-status mutations require READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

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
