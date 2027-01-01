-- Phase 4C.3 — Migration A: Catalog reference tables & initial collection seed
--
-- Creates:
--   - public.collections (seeded with the 5 approved collections only)
--   - public.species
--   - public.planets
--   - public.colors
--   - public.abilities
--
-- Security:
--   - RLS enabled in the same migration on all five public tables.
--   - Explicit least-privilege SELECT-only grants for anon and authenticated.
--   - No INSERT, UPDATE, DELETE, or TRUNCATE granted to client roles.
--   - Reference data (species, planets, colors, abilities) is NOT populated here.

-- ---------------------------------------------------------------------------
-- public.collections
-- ---------------------------------------------------------------------------

CREATE TABLE public.collections (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  name text NOT NULL,
  description text NOT NULL,
  theme_id text NOT NULL,
  release_year smallint,
  artwork_path text,
  display_order smallint NOT NULL,
  is_combined boolean NOT NULL DEFAULT false,
  is_available boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT collections_slug_unique UNIQUE (slug),
  CONSTRAINT collections_display_order_unique UNIQUE (display_order),
  CONSTRAINT collections_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT collections_name_valid CHECK (
    pg_catalog.btrim(name) <> ''
    AND name = pg_catalog.btrim(name)
    AND name ~ '[^[:space:]]'
    AND name !~ '^[[:space:]]'
    AND name !~ '[[:space:]]$'
    AND name !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT collections_description_valid CHECK (
    pg_catalog.btrim(description) <> ''
    AND description ~ '[^[:space:]]'
  ),
  CONSTRAINT collections_theme_id_valid CHECK (
    theme_id IN (
      'default',
      'classic',
      'alien-force',
      'ultimate-alien',
      'omniverse',
      'master-control'
    )
  ),
  CONSTRAINT collections_display_order_positive CHECK (display_order >= 1),
  CONSTRAINT collections_release_year_consistency CHECK (
    (is_combined = true AND release_year IS NULL)
    OR (
      is_combined = false
      AND release_year IS NOT NULL
      AND release_year BETWEEN 1900 AND 2100
    )
  ),
  CONSTRAINT collections_artwork_path_valid CHECK (
    artwork_path IS NULL
    OR (
      pg_catalog.btrim(artwork_path) <> ''
      AND artwork_path = pg_catalog.btrim(artwork_path)
      AND artwork_path !~ E'[\\x01-\\x1F\\x7F]'
    )
  )
);

ALTER TABLE public.collections ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.collections FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.collections TO anon, authenticated;

CREATE POLICY collections_select_available
  ON public.collections
  FOR SELECT
  TO anon, authenticated
  USING (is_available = true);

-- Idempotent seed of the 5 approved collections (matches frontend registry).
INSERT INTO public.collections (
  slug,
  name,
  description,
  theme_id,
  release_year,
  artwork_path,
  display_order,
  is_combined,
  is_available
)
VALUES
  (
    'classic',
    'Classic',
    'Go back to where the adventure began.',
    'classic',
    2005,
    '/images/collections/classic.webp',
    1,
    false,
    true
  ),
  (
    'alien-force',
    'Alien Force',
    'Discover a new generation of alien abilities.',
    'alien-force',
    2008,
    '/images/collections/alien-force.webp',
    2,
    false,
    true
  ),
  (
    'ultimate-alien',
    'Ultimate Alien',
    'Explore the power of evolved transformations.',
    'ultimate-alien',
    2010,
    '/images/collections/ultimate-alien.webp',
    3,
    false,
    true
  ),
  (
    'omniverse',
    'Omniverse',
    'Explore a universe of extraordinary possibilities.',
    'omniverse',
    2012,
    '/images/collections/omniverse.webp',
    4,
    false,
    true
  ),
  (
    'master-control',
    'Master Control',
    'All four collections. One ultimate challenge.',
    'master-control',
    NULL,
    '/images/collections/master-control.webp',
    5,
    true,
    true
  )
ON CONFLICT (slug) DO NOTHING;

-- ---------------------------------------------------------------------------
-- public.species
-- ---------------------------------------------------------------------------

CREATE TABLE public.species (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  name text NOT NULL,
  description text,
  CONSTRAINT species_slug_unique UNIQUE (slug),
  CONSTRAINT species_name_unique UNIQUE (name),
  CONSTRAINT species_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT species_name_valid CHECK (
    pg_catalog.btrim(name) <> ''
    AND name = pg_catalog.btrim(name)
    AND name ~ '[^[:space:]]'
    AND name !~ '^[[:space:]]'
    AND name !~ '[[:space:]]$'
    AND name !~ E'[\\x01-\\x1F\\x7F]'
  )
);

ALTER TABLE public.species ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.species FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.species TO anon, authenticated;

CREATE POLICY species_select_public
  ON public.species
  FOR SELECT
  TO anon, authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- public.planets
-- ---------------------------------------------------------------------------

CREATE TABLE public.planets (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  name text NOT NULL,
  description text,
  CONSTRAINT planets_slug_unique UNIQUE (slug),
  CONSTRAINT planets_name_unique UNIQUE (name),
  CONSTRAINT planets_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT planets_name_valid CHECK (
    pg_catalog.btrim(name) <> ''
    AND name = pg_catalog.btrim(name)
    AND name ~ '[^[:space:]]'
    AND name !~ '^[[:space:]]'
    AND name !~ '[[:space:]]$'
    AND name !~ E'[\\x01-\\x1F\\x7F]'
  )
);

ALTER TABLE public.planets ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.planets FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.planets TO anon, authenticated;

CREATE POLICY planets_select_public
  ON public.planets
  FOR SELECT
  TO anon, authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- public.colors
-- ---------------------------------------------------------------------------

CREATE TABLE public.colors (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  name text NOT NULL,
  hex text,
  CONSTRAINT colors_slug_unique UNIQUE (slug),
  CONSTRAINT colors_name_unique UNIQUE (name),
  CONSTRAINT colors_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT colors_name_valid CHECK (
    pg_catalog.btrim(name) <> ''
    AND name = pg_catalog.btrim(name)
    AND name ~ '[^[:space:]]'
    AND name !~ '^[[:space:]]'
    AND name !~ '[[:space:]]$'
    AND name !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT colors_hex_valid CHECK (
    hex IS NULL OR hex ~ '^#[0-9A-Fa-f]{6}$'
  )
);

ALTER TABLE public.colors ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.colors FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.colors TO anon, authenticated;

CREATE POLICY colors_select_public
  ON public.colors
  FOR SELECT
  TO anon, authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- public.abilities
-- ---------------------------------------------------------------------------

CREATE TABLE public.abilities (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL,
  name text NOT NULL,
  category text,
  description text,
  CONSTRAINT abilities_slug_unique UNIQUE (slug),
  CONSTRAINT abilities_name_unique UNIQUE (name),
  CONSTRAINT abilities_slug_kebab CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  CONSTRAINT abilities_name_valid CHECK (
    pg_catalog.btrim(name) <> ''
    AND name = pg_catalog.btrim(name)
    AND name ~ '[^[:space:]]'
    AND name !~ '^[[:space:]]'
    AND name !~ '[[:space:]]$'
    AND name !~ E'[\\x01-\\x1F\\x7F]'
  ),
  CONSTRAINT abilities_category_valid CHECK (
    category IS NULL
    OR (
      pg_catalog.btrim(category) <> ''
      AND category = pg_catalog.btrim(category)
      AND category !~ '^[[:space:]]'
      AND category !~ '[[:space:]]$'
      AND category !~ E'[\\x01-\\x1F\\x7F]'
    )
  )
);

ALTER TABLE public.abilities ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.abilities FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.abilities TO anon, authenticated;

CREATE POLICY abilities_select_public
  ON public.abilities
  FOR SELECT
  TO anon, authenticated
  USING (true);
