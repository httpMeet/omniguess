<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:nextjs-agent-upgrade -->

## Next.js upgrade reminders

Upgrade reminders emitted by this project's installed Next.js CLI during `next dev` or `next build` are part of the `experimental.agentUpgrade` workflow. Follow these reminders' instructions while respecting user instructions declining upgrades.

<!-- END:nextjs-agent-upgrade -->

## OmniGuess

- Work only on the phase explicitly approved by the user. See [the roadmap](docs/ROADMAP.md). Stop for review before implementing future phases. Mark a phase complete only after verification.
- Preserve unrelated work. Do not commit, push or deploy automatically. Obtain explicit approval before changing dependencies or the lockfile. Use npm.
- Use Next.js App Router, React and strict TypeScript. Default to Server Components. Isolate interactive client code. Use Route Handlers for APIs, Supabase JS and SQL migrations for persistence, Auth and Storage. Avoid Express and ORMs.
- Keep business logic independent of UI. Co-locate domain code under src/features. Use @/* imports within src and avoid cycles. Update docs/ARCHITECTURE.md whenever architecture changes.
- Use kebab-case paths, PascalCase components and types, camelCase functions and use-prefixed hooks. Respect Next.js file conventions.
- Preserve Tailwind CSS, shadcn/ui Base Nova, Base UI, Geist, Lucide React and semantic theme tokens. Build mobile-first with keyboard access. Use Zustand for shared client state, Zod for runtime validation, Motion for animation and Howler.js for audio when needed.
- Never expose private keys or secret answers. Authorize sessions, validate guesses, prevent duplicates, enforce hint thresholds and calculate scores on the server. Protect leaderboard writes and apply Supabase RLS.
- Run npm run format, npm run format:check, npm run lint, npm run typecheck and npm run build. Verify npm run dev and check UI changes at desktop and mobile sizes when possible. Report failures without suppressing them.
- Follow [the design system](docs/DESIGN_SYSTEM.md). Use semantic Tailwind utilities and centralized CSS tokens instead of hardcoded component colors or parallel styling systems. Register themes in src/config/themes.ts and use useTheme for changes.
- Preserve AA contrast, keyboard focus, reduced motion and explicit labels or icons alongside comparison colors. Verify new palettes in the development preview and keep it inaccessible in production.
