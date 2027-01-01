# Architecture

OmniGuess uses one Next.js App Router application. The homepage renders statically and activates in the browser without backend requests.

## Ownership

| Path                                         | Responsibility                                                                    |
| -------------------------------------------- | --------------------------------------------------------------------------------- |
| src/app                                      | Layout, route composition, global CSS, recovery states and future Route Handlers  |
| src/components/ui                            | shadcn/ui primitives using Base UI and Nova                                       |
| src/components/layout, src/components/shared | Shared layout and cross-feature presentation                                      |
| src/features                                 | Domains named home, game, aliens, leaderboard, auth, profile and achievements     |
| src/config, src/constants                    | Application settings and reusable fixed values                                    |
| src/hooks, src/stores                        | Shared React hooks and future cross-feature client state                          |
| src/lib                                      | Generic helpers including `cn` and Supabase client factories (`src/lib/supabase`) |
| src/services                                 | Shared operations across integrations                                             |
| src/types, src/data                          | Shared contracts and non-sensitive static data                                    |
| public/images                                | Public aliens, backgrounds and icons                                              |
| public/audio                                 | Public transformations and effects                                                |
| docs                                         | Architecture, workflow and phase boundaries                                       |

Keep components, hooks, types, utilities and business rules inside their feature until reuse justifies extraction. Routes compose features. Shared code must not import routes or features. Keep domain calculations independent of JSX and browser APIs.

## Runtime boundaries

Use Server Components by default. Isolate browser APIs, events and reactive state in small Client Components. The error boundary requires a client component for retry. Pass only safe, serializable data to the browser. Prefer local React state for isolated controls. Introduce Zustand when multiple client views need the same state. Keep authoritative game state on the server.

## Supabase client foundation

Phase 4A introduces lazy public environment validation in `src/config/env.ts` and two typed client factories without database tables, migrations, RLS policies, or authentication UI:

- `src/lib/supabase/client.ts` — Browser client via `createBrowserClient` (`@supabase/ssr`, singleton, rejects server calls).
- `src/lib/supabase/server.ts` — Request-scoped server client guarded by `import 'server-only'`, using `createServerClient` with async `cookies()` (`getAll` / `setAll`) and safe Server Component cookie-write handling.

Neither factory runs in the root layout or static routes, preserving static rendering and Cache Components. Connectivity can be checked with `npm run check:supabase` (`scripts/check-supabase.mjs`). See [Supabase setup](SUPABASE_SETUP.md) for environment rules and future `Database` type integration (`src/types/database.ts`).

## Planned persistence and security

The complete logical database architecture, data dictionary, Mermaid ER diagrams, security model, lifecycle diagrams, index strategy, migration plan, and open decisions live under [docs/database/](database/README.md) (Phase 4B — designed and awaiting review).

Future APIs will use Next.js Route Handlers with Zod validation. Supabase JS will access PostgreSQL, Auth and Storage. Manage constraints, permissions and Row Level Security (RLS) through versioned SQL migrations. No ORM or separate Express service is planned.

- Keep secret answers out of client bundles, public media metadata, rendered props and API responses. Keep privileged keys on the server.
- Validate session ownership, game state and each guess on the server. Prevent duplicates with atomic writes and database uniqueness constraints, including concurrent submissions.
- Count accepted incorrect guesses on the server. Release only the eligible hint after three or five misses.
- Calculate scores from trusted events. Reject client-supplied scores and restrict leaderboard writes to verified server results.
- Apply least-privilege RLS to user data and storage. Explicitly authorize privileged operations that bypass RLS. Test access across users and guest sessions.

These boundaries describe future work. Phase 1 creates no clients, APIs, schemas or policies.

## Theme strategy

The [design system](DESIGN_SYSTEM.md) uses six root data-theme palettes. A provider-scoped Zustand store keeps manual preferences separate from temporary collection context. React Context supplies the store instance to useTheme. The root layout remains a Server Component. A small head script applies validated preferences before paint. CSS variables in src/styles feed Tailwind v4 utilities in globals.css, preserving Base Nova semantics. The /dev/themes route returns a missing page outside development.

## Application shell

The root layout renders one server-side AppShell inside the existing ThemeProvider. AppShell supplies the skip link, fixed ambient layer, floating header and scroll target. Pages retain their own main landmark. The shell persists across client navigation, so routes should not add their own canvas, global header or settings provider.

The header reads the pathname, forwards it to NavigationItems and changes a data attribute at the scroll threshold. Navigation configuration lives in src/config/navigation.ts. A null href produces a disabled control. Add a real route before enabling a destination. The profile placeholder has no auth behavior. Mobile navigation and settings share a single controlled GameDialog. Changing its contents keeps the focus trap and scroll lock in one place.

## Homepage and play routing

The application uses dedicated Next.js App Router routes with the URL as the single source of truth:

- `/` — Server Component rendering `HomeScreen` with the server-rendered `DialRings` SVG.
- `/play` — Server Component rendering `CollectionScreen` directly.
- `/play/[collection]` — Server Component using `generateStaticParams` for the five registered collections (`classic`, `alien-force`, `ultimate-alien`, `omniverse`, `master-control`) and rendering `GameModeScreen`. Invalid slugs call `notFound()`. Exports `export const instant = false` to satisfy Next.js 16 Cache Components validation for dynamic `params`.
- `/play/[collection]/[mode]` — Server Component using `generateStaticParams` for all ten valid combinations of collections and modes (`daily`, `unlimited`), rendering `GameplayPlaceholder`. Invalid collection or mode slugs call `notFound()`. Exports `export const instant = false`.

The persistent `AppShell`, `FloatingNavbar`, `AmbientBackground`, `ParticleField`, and `ThemeProvider` remain mounted across client navigations. Navbar active states derive purely from `usePathname()`: `Home` is active on `/`, and `Play` is active on `/play` and all `/play/*` routes.

`HomeFlowProvider`, manual `history.pushState`/`replaceState`, and `popstate` listeners have been removed. Native browser Back/Forward and deterministic in-app Back buttons (`/` from `/play`, `/play` from `/play/[collection]`) drive navigation. Ephemeral in-memory focus restoration in `CollectionScreen` returns keyboard focus to the previously selected card after returning from `/play/[collection]`.

### Collection registry and artwork

Collection metadata lives in `src/features/home/config/collections.ts` typed by `src/features/home/types/collection.ts`. Each entry defines `id`, `name`, `description`, `themeId` (reusing `ThemeId`), `releaseYear` (verified premiere year or `null`), `alienCount` (`null` until dataset phase), `artwork`, `displayOrder`, `isCombined` and `isAvailable`. Collection accents reuse centralized `--palette-*` CSS variables from `src/styles/themes.css` via `data-collection` selectors inside `home.module.css`.

`CollectionArtwork` uses Next.js `Image` (`object-fit: contain`, intrinsic dimensions, responsive `sizes`) to render the supplied WebP assets under `public/images/collections/` while preserving original aspect ratios, transparency and colors. If an image fails to load, it gracefully falls back to the original inline vector SVG illustration matching `fallbackId`.

### Contextual theme integration

`themeScript` in `src/config/themes.ts` resolves the initial root `data-theme` before paint from `localStorage` (`omniguess.theme`) when present, otherwise from the second URL segment on `/play/<collection>` and `/play/<collection>/<mode>`. Manual preferences always take precedence. Each client view calls `setCollectionTheme()` on mount (`null` on `/` and `/play`, `collection.themeId` on `/play/[collection]` and `/play/[collection]/[mode]`) without writing to manual preferences or calling `setTheme()`.

### Game rules configuration

Finalized rules and configurable defaults live in `src/features/game/config/game-rules.ts` and are documented in [docs/GAME_RULES.md](GAME_RULES.md). The daily UTC reset countdown in `src/features/game/components/daily-reset-countdown.tsx` is informational only and recalculates from `Date.now()` each second without drift or hydration mismatch.

## Shell preferences and effects

The theme selector uses the existing theme registry and calls useTheme directly. Visual preferences are a separate browser store in src/hooks/use-visual-preferences.ts. Zustand supplies the default server snapshot, then restores a validated preference object. No user data is written to the server store. System reduced motion is observed as an external signal. Effective reduction is the logical OR of the system request and the application setting.

AmbientBackground controls the presence of the static lighting and grid layers and mounts ParticleField only when movement is allowed. The canvas effect owns the animation frame, ResizeObserver and visibility listener. It preallocates 45 points, draws 12 below 640px, 25 below 1024px and 45 at larger widths. Canvas pixel density is capped at 1.5. The draw loop targets at most 30 paints per second, uses elapsed time capped at 100ms and resets its clock after tab suspension. Two translucent circles provide depth without blur filters. Theme changes refresh the resolved particle color. Cleanup cancels scheduled work and detaches listeners.

Development preview pages import their components statically so Next.js can validate instant navigation. Route guards return 404 outside development, and the client exports resolve to empty components in production. Its static panels remain Server Components and its live controls are isolated in a client module. Production requests follow the not-found path.
