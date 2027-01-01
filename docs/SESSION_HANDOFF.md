# OmniGuess Session Handoff

Current status at end of development session (completed through **Phase 4D.2B.2**).

## Branch & Repository

- **Branch**: `feature/database-foundation`
- **Remote**: `origin` → `https://github.com/httpMeet/omniguess.git`

## Completed Phases

- Phase 01 — Project architecture and foundation
- Phase 02 — Design system and dynamic themes (2A, 2B, 2C)
- Phase 03 — Homepage, collection selection (incl. 3B.2 artwork & 3B.3 App Router routes), and game mode selection / How to Play (3C)
- Phase 04A — Supabase client integration
- Phase 04B — Database architecture, data dictionary, ER diagrams (4B.1 corrections)
- Phase 04C — SQL migrations and constraints (4C.1–4C.5.1, all 21 MVP application tables)
- Phase 04D.1 — Database security, effective permissions, and RLS audit
- Phase 04D.2A — Environment separation and trusted backend foundation (incl. 4D.2A.1 hardening)
- Phase 04D.2B — Secure guest identity, signed cookies, and trusted guest RPCs (incl. 4D.2B.1 & 4D.2B.2 hardening)

## Database State

- **Migrations**: `21` forward-only migrations under `supabase/migrations/` (local Docker only; not pushed to hosted Supabase).
- **Application tables**: `21` (`11 public`, `10 private`), all with RLS enabled.
- **Seeded records**: `collections = 5`, `game_rule_versions = 1` (active approved D2/D3 version).
- **Definer roles**:
  - `omniguess_definer` (`NOLOGIN`, `NOBYPASSRLS`) — deletion anonymization triggers, 29-column two-way allowlist.
  - `omniguess_guest_definer` (`NOLOGIN`, `NOBYPASSRLS`) — 5 `service_role`-only guest RPCs, 45-column two-way allowlist.

## Local Development Startup

```sh
npm run supabase:start         # Start local Supabase Docker (127.0.0.1:54321 / 54322)
npm run env:local              # Sync local creds into .env.development.local (preserves GUEST_COOKIE_SECRET)
npm run env:check              # Offline config + git-ignore validation
npm run dev                    # Start Next.js dev server isolated to local Supabase
```

Local production preview:

```sh
npm run build:local            # Isolated production build (writes .next/omniguess-build-target.json)
npm run start:local            # Verifies matching local build marker before serving
```

Stop local stack cleanly when finished (preserves data):

```sh
npm run supabase:stop
```

## Environment Separation

- **`.env.example`** — Tracked placeholder template only.
- **`.env.development.local`** — Git-ignored local Docker credentials + generated `GUEST_COOKIE_SECRET` (mode `0600`).
- **`.env.local`** — Developer hosted credentials; never used or modified by local scripts.
- **`scripts/with-local-env.mjs`** — Explicitly injects all managed local variables and sets `GUEST_COOKIE_PREVIOUS_SECRET=""` when absent locally so lower-priority `.env.local` cannot leak into local builds/runs.
- Hosted deployment builds must explicitly run `npm run build:hosted`.

## Verification Commands

```sh
npm run format:check
npm run lint
npm run typecheck
npm run test:env               # 24/24 shared validation tests
npm run test:guest             # 8/8 token & cookie unit tests
npm run test:guest:service     # 10/10 real guest service + Zod response tests
npm run check:supabase:local   # Local loopback publishable + privileged admin auth
npm run test:supabase:security # Authenticated + anon PostgREST HTTP security checks
npm run test:guest:http        # Complete 15/15 guest RPC HTTP matrix
```

## Next Phase

- **Phase 4D.2C** — API foundation and rate limiting.
- **Phase 4E** — Database integration verification.

## Outstanding Minor Notes

- Simultaneous very-first gameplay start requests from two brand-new tabs with no existing cookie can each mint a separate guest identity until the first response cookie is stored.
- Live `npm run start:local` daemon HTTP smoke test was not executed during Phase 4D.2B.2 (build + wrapper injection passed).
- Do not apply local migrations to hosted Supabase until explicitly approved.
