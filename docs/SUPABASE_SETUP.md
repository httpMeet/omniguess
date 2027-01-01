# Supabase Setup & Environment Separation

OmniGuess defaults to **local Supabase Docker** (`http://127.0.0.1:54321` / PostgreSQL `127.0.0.1:54322`) for development and local production previews. Hosted Supabase is used only when `SUPABASE_TARGET=hosted` is explicitly configured by deployment infrastructure.

## Environment Files & Precedence

| File                     | Purpose                                                  | Git Status  |
| ------------------------ | -------------------------------------------------------- | ----------- |
| `.env.example`           | Placeholder-only template documenting all variables      | Tracked     |
| `.env.development.local` | Local Docker overrides (mode `0600`, `local` target)     | Git-ignored |
| `.env.local`             | Developer hosted credentials (never used locally)        | Git-ignored |
| Deployment env vars      | Hosted production environment (`SUPABASE_TARGET=hosted`) | Platform    |

All managed local commands (`npm run dev`, `npm run build`, `npm run build:local`, `npm run start:local`) execute through `scripts/with-local-env.mjs`, which:

- Requires all 5 managed variables (`NEXT_PUBLIC_APP_URL`, `SUPABASE_TARGET`, `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`).
- Validates using shared rules in `src/config/supabase-env-core.mjs` (exact local origin `http://127.0.0.1:54321`, strict key formats, valid legacy JWT roles, distinct keys).
- Rejects conflicting inherited `process.env` overrides before Next.js reads any `.env` file.
- Never falls back silently to hosted `.env.local`.

For explicit hosted deployment builds, use `npm run build:hosted`.

## Safe Local Workflow Commands

```sh
npm run supabase:start         # Start local Supabase Docker stack
npm run env:local              # Sync local creds into .env.development.local (0600)
npm run env:check              # Offline config + git-ignore diagnostic (no secrets printed)
npm run test:env               # Run 24 shared env validation tests (synthetic values only)
npm run check:supabase:local   # Verify local loopback publishable + privileged admin auth
npm run test:supabase:security # Run authenticated + anon PostgREST HTTP security suite
npm run build:local            # Production-mode build isolated to local Supabase
npm run start:local            # Serve local production preview isolated to local Supabase
```

## Client Architecture

1. **`src/lib/supabase/client.ts`** — Browser singleton using publishable credentials only.
2. **`src/lib/supabase/server.ts`** — Request-scoped SSR client using publishable credentials and cookies (`import 'server-only'`).
3. **`src/lib/supabase/admin.ts`** — Privileged server-only client using `SUPABASE_SECRET_KEY` (`import 'server-only'`, `persistSession: false`, `autoRefreshToken: false`, `detectSessionInUrl: false`). Never import from client components or barrel files.

> **Note:** Possessing `SUPABASE_SECRET_KEY` does **not** expose the unexposed `private` schema through PostgREST. Future gameplay operations invoke narrowly scoped authorized RPCs.

## Troubleshooting

- **Local stack stopped**: Run `npm run supabase:start` then `npm run env:local`.
- **Conflicting process env override**: Unset any shell-exported `NEXT_PUBLIC_SUPABASE_*` or `SUPABASE_*` variable reported by `npm run env:check`.
- **Invalid local origin / fake key**: Re-run `npm run env:local` to pull verified credentials from the running `omniguess` local stack.
