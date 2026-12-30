# Development workflow

## Code conventions

- Read the relevant installed Next.js guide in `node_modules/next/dist/docs/app` before modifying routes or configuration.
- Use strict TypeScript, narrow unknown inputs and avoid explicit any or unnecessary assertions. Use Zod at runtime trust boundaries.
- Name components and types in PascalCase, functions and variables in camelCase, hooks with a use prefix and files and folders in kebab-case. Follow App Router filenames.
- Use `@/*` for imports within src. Keep imports acyclic and business logic separate from presentation.
- Start with Server Components. Add a client boundary only where required. Use semantic HTML, visible focus, keyboard-accessible actions and mobile-first Tailwind utilities.
- Run Prettier for two-space indentation, single quotes, semicolons, trailing commas, parentheses around arrow parameters, 100-column wrapping and Tailwind ordering.

## Branches and commits

Create short-lived branches from main such as `feat/site-config` or `fix/error-retry`. Keep each pull request scoped to an approved phase. Use Conventional Commits with a type, optional scope and imperative summary, for example `feat(app): add themed route fallbacks`. Use fix, docs, refactor, test or chore where appropriate.

## Verification

Run from the repository root. Review changes made by formatting. Run the development server separately and open the app on desktop and mobile. Check a missing route and navigate home using the keyboard.

```sh
npm run format
npm run format:check
npm run lint
npm run typecheck
npm run build
npm run dev
```

## Review checklist

- [ ] Changes stay within the current phase and preserve unrelated work.
- [ ] No credentials, secret answers or privileged state cross into public output.
- [ ] Server validation and authorization cover any new input or data access.
- [ ] Loading, error and missing-page paths have appropriate feedback or recovery.
- [ ] Mobile layout, contrast, keyboard navigation and visible focus were checked.
- [ ] Verification passes without suppressed errors. Dependencies and lockfile changes have approval.
- [ ] Architecture and setup documentation reflect the change.
