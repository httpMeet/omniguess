# Architecture

OmniGuess uses one Next.js App Router application. Phase 1 renders a static development page. “System Online” is placeholder copy and does not check any backend.

## Ownership

| Path                                         | Responsibility                                                                            |
| -------------------------------------------- | ----------------------------------------------------------------------------------------- |
| src/app                                      | Layout, route composition, global CSS, recovery states and future Route Handlers          |
| src/components/ui                            | shadcn/ui primitives using Base UI and Nova                                               |
| src/components/layout, src/components/shared | Shared layout and cross-feature presentation                                              |
| src/features                                 | Domains named game, aliens, leaderboard, auth, profile and achievements                   |
| src/config, src/constants                    | Application settings and reusable fixed values                                            |
| src/hooks, src/stores                        | Shared React hooks and future cross-feature client state                                  |
| src/lib                                      | Generic helpers including the existing cn export and reserved Supabase integration folder |
| src/services                                 | Shared operations across integrations                                                     |
| src/types, src/data                          | Shared contracts and non-sensitive static data                                            |
| public/images                                | Public aliens, backgrounds and icons                                                      |
| public/audio                                 | Public transformations and effects                                                        |
| docs                                         | Architecture, workflow and phase boundaries                                               |

Keep components, hooks, types, utilities and business rules inside their feature until reuse justifies extraction. Routes compose features. Shared code must not import routes or features. Keep domain calculations independent of JSX and browser APIs.

## Runtime boundaries

Use Server Components by default. Isolate browser APIs, events and reactive state in small Client Components. The error boundary requires a client component for retry. Pass only safe, serializable data to the browser. Prefer local React state for isolated controls. Introduce Zustand when multiple client views need the same state. Keep authoritative game state on the server.

## Planned persistence and security

Future APIs will use Next.js Route Handlers with Zod validation. Supabase JS will access PostgreSQL, Auth and Storage. Manage constraints, permissions and Row Level Security (RLS) through versioned SQL migrations. No ORM or separate Express service is planned.

- Keep secret answers out of client bundles, public media metadata, rendered props and API responses. Keep privileged keys on the server.
- Validate session ownership, game state and each guess on the server. Prevent duplicates with atomic writes and database uniqueness constraints, including concurrent submissions.
- Count accepted incorrect guesses on the server. Release only the eligible hint after three or five misses.
- Calculate scores from trusted events. Reject client-supplied scores and restrict leaderboard writes to verified server results.
- Apply least-privilege RLS to user data and storage. Explicitly authorize privileged operations that bypass RLS. Test access across users and guest sessions.

These boundaries describe future work. Phase 1 creates no clients, APIs, schemas or policies.

## Theme strategy

The root layout sets dark mode and a default data-theme attribute. Tailwind maps semantic utilities to CSS variables in globals.css. Future collections can override those variables on html using data-theme selectors. Keep component classes stable, verify foreground contrast and keyboard focus, and preserve Base Nova tokens across themes.
