# OmniGuess

OmniGuess is an alien guessing game in development. Activate the dial or select Play Now to preview the transition to collection selection. Back restores the hero. Gameplay and accounts are planned in the [roadmap](docs/ROADMAP.md).

## Stack

- Next.js 16 App Router, React 19, strict TypeScript and npm
- Tailwind CSS 4 with Turbopack, shadcn/ui Base Nova, Base UI, Geist and Lucide React
- ESLint, Prettier and Tailwind class sorting
- Installed for later phases — Supabase PostgreSQL, Auth and Storage via Supabase JS and SSR, Zustand, Zod, Motion and Howler.js

## Local setup

Use Node.js 22 or newer and npm. From the repository root, install the locked packages and start development.

```sh
npm ci
npm run dev
```

Open [localhost:3000](http://localhost:3000). The homepage lives in `src/features/home` and is composed in `src/app/page.tsx`. The initial compilation and production build need access to Google Fonts for Geist.

## Environment

No environment file or credentials are required. To change the metadata base URL, copy the template with `cp .env.example .env.local`, set `NEXT_PUBLIC_APP_URL` to an absolute URL and restart development. The default is `http://localhost:3000`.

Leave `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` empty in Phase 1. All `NEXT_PUBLIC_` values are public. Keep `SUPABASE_SECRET_KEY` server-only and out of version control. There is no database connection.

## Commands

| npm run         | Purpose                                        |
| --------------- | ---------------------------------------------- |
| dev             | Start development with hot reload              |
| build           | Compile the production application             |
| start           | Serve a completed production build             |
| lint            | Check ESLint rules                             |
| lint:fix        | Apply available ESLint fixes                   |
| format          | Format files and sort Tailwind classes         |
| format:check    | Check formatting without writing               |
| typecheck       | Generate App Router types and check TypeScript |
| check:supabase  | Verify Supabase Data API connectivity safely   |
| supabase:start  | Start local Supabase Docker stack              |
| supabase:stop   | Stop local Supabase Docker stack               |
| supabase:status | Show local Supabase service status             |

## Project structure

`src/app` owns routes and styling. `src/config` holds site metadata. Shared UI belongs in `src/components` and domain code in `src/features`. Shared support folders include `constants`, `hooks`, `lib`, `services`, `stores`, `types` and `data` under `src`. Public media belongs in `public/images` and `public/audio`.

Read the [architecture](docs/ARCHITECTURE.md) and [development workflow](docs/DEVELOPMENT.md) before contributing.
