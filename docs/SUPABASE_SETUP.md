# Supabase Setup

OmniGuess uses Supabase for PostgreSQL persistence, Auth, and Storage via `@supabase/supabase-js` and `@supabase/ssr`. Phase 4A integrates lazy client factories and a read-only connectivity check without introducing tables, migrations, RLS policies, or authentication flows.

## Environment Variables

Configure values in `.env.local` (already ignored by `.gitignore`):

```env
NEXT_PUBLIC_APP_URL=http://localhost:3000
NEXT_PUBLIC_SUPABASE_URL=https://your-project-ref.supabase.co
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_key_here
SUPABASE_SECRET_KEY=
```

- `NEXT_PUBLIC_APP_URL` — Public application base URL (defaults to `http://localhost:3000`).
- `NEXT_PUBLIC_SUPABASE_URL` — Public Supabase project URL.
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` — Public client key (`sb_publishable_*`). Safe for browser bundles when paired with Row Level Security.
- `SUPABASE_SECRET_KEY` — Reserved for future server-only privileged operations. Not read or required in Phase 4A. Never expose this value to client code or commit it.

### Publishable vs Secret Keys

- **Publishable keys (`sb_publishable_*`)** are sent in the `apikey` header by Supabase clients. They must **never** be sent as `Authorization: Bearer` JWTs.
- **Secret keys (`sb_secret_*`)** and legacy `service_role` JWTs bypass Row Level Security. `src/config/env.ts` and `scripts/check-supabase.mjs` explicitly reject them if accidentally placed in `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`.

## Environment Validation

[src/config/env.ts](../src/config/env.ts) provides Zod-based lazy validation:

- `getAppUrl()` — Validates `NEXT_PUBLIC_APP_URL` with fallback to `http://localhost:3000`.
- `getSupabasePublicConfig()` — Validates `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` using explicit `process.env.NEXT_PUBLIC_*` references compatible with Next.js client bundling.
- Validation runs lazily when a Supabase client is requested so static routes continue building without live credentials.
- Error messages never echo raw environment variable values.

## Client Factories

| Module                       | Runtime                                             | Notes                                                                                                   |
| ---------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `src/lib/supabase/client.ts` | Browser (Client Components)                         | Uses `createBrowserClient` with `isSingleton: true`. Rejects server-side execution.                     |
| `src/lib/supabase/server.ts` | Server (Server Components, Route Handlers, Actions) | Protected with `import 'server-only'`. Request-scoped via `await cookies()` with `getAll` and `setAll`. |

Neither client is initialized inside the root layout or homepage, preserving static rendering and Cache Components behavior. In Server Components, cookie write restrictions are handled safely while unexpected errors are re-thrown.

## Connection Verification

Run the read-only connectivity check:

```sh
npm run check:supabase
```

The script loads `.env.local` (if variables are not already set in the environment), validates configuration, and sends a `GET /rest/v1/` request with the `apikey` header and a 10-second timeout. Modern Supabase projects restrict OpenAPI root discovery on `/rest/v1/` for publishable keys (`HTTP 401`); when that happens, the script confirms API key acceptance via `GET /auth/v1/settings` using only the `apikey` header. It never prints URLs, keys, headers, response bodies, or schemas.

Expected output when configured and reachable:

```text
Environment configuration: Valid
Supabase Data API: Reachable
API key authentication: Accepted (via /auth/v1/settings; /rest/v1/ root restricted)
Connection verification: Passed
```

> **Note:** This check verifies endpoint reachability and API key acceptance only. It does **not** verify database tables, read/write permissions, or Row Level Security policies.

See [local development guide](database/LOCAL_DEVELOPMENT.md) for the isolated Docker Supabase stack (`npm run supabase:start`, `npm run supabase:status`, `npm run supabase:stop`). Keep `.env.local` pointed at your intended hosted project and never overwrite it automatically.

## Common Errors

| Message                                      | Cause & Resolution                                                               |
| -------------------------------------------- | -------------------------------------------------------------------------------- |
| `NEXT_PUBLIC_SUPABASE_URL is missing`        | Add the project URL to `.env.local`.                                             |
| `NEXT_PUBLIC_SUPABASE_URL is not a valid`    | Ensure the value includes `https://` and has no surrounding whitespace or typos. |
| `...must be a publishable key, not secret`   | Replace `sb_secret_*` / `service_role` with your `sb_publishable_*` key.         |
| `Network error`                              | Check internet connectivity, DNS, firewall rules, or project status.             |
| `Request timed out`                          | Endpoint did not respond within 10 seconds; retry or check Supabase status.      |
| `API key authentication: Rejected (401/403)` | Confirm the publishable key matches the configured Supabase project.             |

## Future Phases

- **Database types (Phase 4B/4C):** Generated PostgreSQL TypeScript types will live in `src/types/database.ts` and be supplied to `createBrowserClient<Database>` and `createServerClient<Database>`.
- **Authentication (Phase 11):** Session refresh proxy/middleware, login UI, and OAuth callbacks will build on these existing browser and server clients.
- **Security boundaries:** Keep authoritative scoring, hint unlocking, guess validation, and leaderboard writes on the server with least-privilege RLS.
