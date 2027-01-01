-- Phase 4C.3.1 — Forward-only Catalog Integrity & Media Security Hardening
--
-- Notes:
-- - Does NOT modify previously applied migrations.
-- - Hardens public.aliens height checks against PostgreSQL numeric 'NaN'.
-- - Enforces approved public.alien_media buckets, media_type, and spoiler-safety matrix.
-- - Validates relative object_path (blocks absolute/signed URLs, traversal, empty segments).
-- - Changes alien_media.collection_id FK from ON DELETE SET NULL to ON DELETE RESTRICT so
--   deleting an unavailable collection cannot turn restricted media into collection-independent
--   publicly visible media.
-- - Tightens public.alien_media RLS SELECT policy.

-- ---------------------------------------------------------------------------
-- 1. public.aliens — Reject PostgreSQL numeric NaN in height columns
-- ---------------------------------------------------------------------------

ALTER TABLE public.aliens
  ADD CONSTRAINT aliens_height_cm_not_nan
    CHECK (height_cm IS NULL OR height_cm <> 'NaN'::numeric),
  ADD CONSTRAINT aliens_height_max_cm_not_nan
    CHECK (height_max_cm IS NULL OR height_max_cm <> 'NaN'::numeric);

-- ---------------------------------------------------------------------------
-- 2. public.alien_media — Bucket, media_type, spoiler-safety & path hardening
-- ---------------------------------------------------------------------------

ALTER TABLE public.alien_media
  DROP CONSTRAINT alien_media_bucket_valid,
  ADD CONSTRAINT alien_media_bucket_valid
    CHECK (bucket IN ('public-aliens', 'private-spoilers')),
  ADD CONSTRAINT alien_media_bucket_type_safety
    CHECK (
      (
        bucket = 'public-aliens'
        AND media_type = 'portrait'
        AND is_spoiler_safe = true
      )
      OR (
        bucket = 'private-spoilers'
        AND is_spoiler_safe = false
        AND media_type IN ('portrait', 'silhouette', 'transformation_audio')
      )
    ),
  ADD CONSTRAINT alien_media_object_path_relative
    CHECK (
      object_path !~ '^[a-zA-Z][a-zA-Z0-9+.-]*:'
      AND object_path !~ '^/'
      AND object_path !~ '/$'
      AND object_path !~ '//'
      AND object_path !~ '[?#\\]'
      AND object_path !~ '(^|/)\.\.?(/|$)'
    );

-- Prevent deleting a collection from nulling collection_id and exposing restricted media.
ALTER TABLE public.alien_media
  DROP CONSTRAINT alien_media_collection_id_fkey,
  ADD CONSTRAINT alien_media_collection_id_fkey
    FOREIGN KEY (collection_id)
    REFERENCES public.collections (id)
    ON DELETE RESTRICT;

-- Strengthen RLS: public reads require eligible alien, explicit spoiler-safe flag,
-- approved public bucket & media type, and (if collection-scoped) an available collection.
DROP POLICY alien_media_select_safe_eligible ON public.alien_media;

CREATE POLICY alien_media_select_safe_eligible
  ON public.alien_media
  FOR SELECT
  TO anon, authenticated
  USING (
    is_spoiler_safe = true
    AND bucket = 'public-aliens'
    AND media_type = 'portrait'
    AND EXISTS (
      SELECT 1
      FROM public.aliens AS a
      WHERE a.id = alien_media.alien_id
        AND a.eligibility_status = 'eligible'
    )
    AND (
      collection_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.collections AS c
        WHERE c.id = alien_media.collection_id
          AND c.is_available = true
      )
    )
  );
