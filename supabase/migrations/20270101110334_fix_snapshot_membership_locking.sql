-- Phase 4C.5 — Migration A: Deterministic parent-row locking for snapshot publication
--
-- Fixes the carry-forward concurrency gap from Phase 4C.4.1:
--   Previously, private.validate_dataset_revision_publication() used FOR SHARE on
--   public.aliens and existing alien_collections rows, which did not block concurrent
--   INSERT of a new membership row.
--
-- Solution:
--   Coordinate ALL per-alien membership mutations (INSERT/UPDATE/DELETE on
--   public.alien_collections) and dataset revision publication
--   (INSERT on private.alien_dataset_revisions) by acquiring FOR UPDATE on the parent
--   public.aliens row FIRST (strict ascending id order when UPDATE changes alien_id).
--   No global locking is used; unrelated aliens run in full parallel.

CREATE OR REPLACE FUNCTION private.lock_alien_for_membership_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_first_id bigint;
  v_second_id bigint;
BEGIN
  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Direct collection membership mutations require READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

  IF TG_OP = 'INSERT' THEN
    PERFORM 1 FROM public.aliens AS a WHERE a.id = NEW.alien_id FOR UPDATE;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    PERFORM 1 FROM public.aliens AS a WHERE a.id = OLD.alien_id FOR UPDATE;
    RETURN OLD;
  ELSE
    -- UPDATE: lock both alien rows in ascending id order to avoid deadlocks.
    IF OLD.alien_id = NEW.alien_id THEN
      PERFORM 1 FROM public.aliens AS a WHERE a.id = NEW.alien_id FOR UPDATE;
    ELSE
      v_first_id := pg_catalog.least(OLD.alien_id, NEW.alien_id);
      v_second_id := pg_catalog.greatest(OLD.alien_id, NEW.alien_id);
      PERFORM 1 FROM public.aliens AS a WHERE a.id = v_first_id FOR UPDATE;
      PERFORM 1 FROM public.aliens AS a WHERE a.id = v_second_id FOR UPDATE;
    END IF;
    RETURN NEW;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION private.lock_alien_for_membership_change()
  FROM PUBLIC, anon, authenticated;

-- Named with leading 'a_' so PostgreSQL fires this parent-alien lock BEFORE
-- alien_collections_prevent_combined (alphabetical BEFORE trigger order).
CREATE TRIGGER a_alien_collections_lock_parent_alien
  BEFORE INSERT OR UPDATE OR DELETE ON public.alien_collections
  FOR EACH ROW
  EXECUTE FUNCTION private.lock_alien_for_membership_change();

CREATE OR REPLACE FUNCTION private.validate_dataset_revision_publication()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_isolation text;
  v_alien_slug text;
  v_eligibility text;
  v_snap_slug text;
  v_snap_collections text[];
  v_live_collections text[];
  v_bad_slug text;
BEGIN
  v_isolation := pg_catalog.current_setting('transaction_isolation');
  IF v_isolation <> 'read committed' THEN
    RAISE EXCEPTION
      'Dataset revision publication requires READ COMMITTED isolation (got %)',
      v_isolation
      USING ERRCODE = 'feature_not_supported';
  END IF;

  -- Acquire FOR UPDATE on the parent alien row to serialize deterministically with
  -- concurrent INSERT, UPDATE, and DELETE on public.alien_collections for this alien.
  SELECT a.slug, a.eligibility_status
  INTO v_alien_slug, v_eligibility
  FROM public.aliens AS a
  WHERE a.id = NEW.alien_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Referenced alien % does not exist', NEW.alien_id
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF v_eligibility <> 'eligible' THEN
    RAISE EXCEPTION
      'Cannot publish dataset revision for alien % with eligibility_status "%"',
      NEW.alien_id,
      v_eligibility
      USING ERRCODE = 'check_violation';
  END IF;

  v_snap_slug := NEW.attribute_snapshot ->> 'slug';
  IF v_snap_slug IS DISTINCT FROM v_alien_slug THEN
    RAISE EXCEPTION
      'Dataset revision slug "%" does not match alien % slug "%"',
      v_snap_slug,
      NEW.alien_id,
      v_alien_slug
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT COALESCE(
    pg_catalog.array_agg(elem ORDER BY elem),
    '{}'::text[]
  )
  INTO v_snap_collections
  FROM pg_catalog.jsonb_array_elements_text(NEW.attribute_snapshot -> 'collections') AS elem;

  SELECT s.slug
  INTO v_bad_slug
  FROM pg_catalog.unnest(v_snap_collections) AS s(slug)
  LEFT JOIN public.collections AS c ON c.slug = s.slug
  WHERE c.id IS NULL OR c.is_combined = true
  LIMIT 1;

  IF FOUND THEN
    RAISE EXCEPTION
      'Dataset revision collection "%" is nonexistent or combined (primary collections only)',
      v_bad_slug
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT COALESCE(
    pg_catalog.array_agg(c.slug ORDER BY c.slug),
    '{}'::text[]
  )
  INTO v_live_collections
  FROM public.alien_collections AS ac
  INNER JOIN public.collections AS c ON c.id = ac.collection_id
  WHERE ac.alien_id = NEW.alien_id
    AND c.is_combined = false;

  IF v_snap_collections IS DISTINCT FROM v_live_collections THEN
    RAISE EXCEPTION
      'Dataset revision collections % do not match alien % live primary memberships %',
      v_snap_collections,
      NEW.alien_id,
      v_live_collections
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.validate_dataset_revision_publication()
  FROM PUBLIC, anon, authenticated;
