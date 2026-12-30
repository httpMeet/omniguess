# OmniGuess design system

Use dark surfaces, generous spacing and clear hierarchy. Reserve saturated colors for actions, focus and short highlights. Use angular panels for technical information and softer corners for interactive controls. The development reference lives at [the theme studio](http://localhost:3000/dev/themes). Run `npm run dev` and open that route to compare palettes, simulate context, reset preferences and tab through controls.

## Palette reference

| ID             | Display name   | Primary | Background | Surface | Foreground |
| -------------- | -------------- | ------- | ---------- | ------- | ---------- |
| default        | Default        | #39FF14 | #050805    | #0D140F | #F4FFF4    |
| classic        | Classic        | #8BFF00 | #071005    | #101B0A | #F5FFE8    |
| alien-force    | Alien Force    | #00FF88 | #03100B    | #081E16 | #EAFFF5    |
| ultimate-alien | Ultimate Alien | #00D9FF | #030B14    | #081827 | #EAFBFF    |
| omniverse      | Omniverse      | #B6FF00 | #101405    | #1A210B | #F8FFE9    |
| master-control | Master Control | #A855F7 | #0C0514    | #190D27 | #FAF0FF    |

## Semantic colors

Set palette values in `src/styles/themes.css`. Tailwind v4 maps them in `src/app/globals.css`. Use utilities such as `bg-surface text-foreground`. Keep component styles independent of theme IDs.

| Tokens                                               | Purpose                                                                                                |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| background, background-elevated                      | Page canvas and inset regions                                                                          |
| surface, surface-elevated                            | Panels and raised content                                                                              |
| foreground, muted-foreground                         | Main copy and supporting text                                                                          |
| primary, secondary, accent                           | Main action, supporting action and subtle emphasis. Pair each with its corresponding -foreground token |
| border, input, ring                                  | Decorative separator, visible input boundary and focus outline                                         |
| destructive, success, warning, information           | Status labels on dark surfaces                                                                         |
| glow, glow-subtle, glow-strong                       | Base color and translucent effect colors                                                               |
| grid, particle, panel, panel-border                  | Reserved decorative colors and panel treatment                                                         |
| highlight                                            | Readable emphasis and links on dark surfaces                                                           |
| match-exact, match-partial, match-incorrect          | Stable comparison outcomes                                                                             |
| attribute-unknown, attribute-higher, attribute-lower | Stable unknown and directional feedback                                                                |

Retain shadcn card, popover, muted, sidebar and chart aliases. Use highlight for small emphasized text on elevated surfaces. Avoid using decorative borders to identify controls.

## Typography

Next.js self-hosts Latin fonts through next/font. Use semantic HTML independently of visual size. The utilities in `src/styles/typography.css` use responsive sizing for display, major headings and scores.

| Family            | Utilities                                                      | Use                                             |
| ----------------- | -------------------------------------------------------------- | ----------------------------------------------- |
| Orbitron 700      | font-display, type-display                                     | Branding, game titles, special headings         |
| Space Grotesk 600 | font-heading, type-h1, type-h2, type-h3                        | Section, card and navigation headings           |
| Geist             | font-sans, type-body-lg, type-body, type-body-sm, type-caption | Descriptions, forms, buttons, supporting text   |
| Geist Mono        | font-mono, type-label, type-score                              | Technical labels, scores, timers and statistics |

## Layout and effects

Use the Tailwind quarter-rem spacing scale. Start mobile-first with `mx-auto w-full max-w-content px-page` for a centered 76rem container. Page padding ranges from 1 to 3rem. Use `gap-section` for 2–4rem between sections and `gap-component` for 0.75–1.5rem within groups.

- Choose rounded-sm, rounded-md or rounded-lg for 6, 8 or 10px at the default root size. Use rounded-panel for a 2px angular corner or rounded-pill for fully rounded ends.
- Use shadow-sm, shadow-md and shadow-lg for elevation. Reserve shadow-glow for subtle decoration, shadow-interactive for interaction emphasis and shadow-highlight for isolated highlights. Keep glow away from body text.
- Use duration-(--duration-fast) for 150ms feedback, normal for 250ms transitions, slow for 400ms reveals and cinematic for 700ms special moments. Pair with ease-interface. CSS removes transition and animation durations under prefers-reduced-motion. Future Motion effects must honor the same preference.

## Theme API

The root layout already wraps children in ThemeProvider. Client Components can use the hook directly.

```tsx
'use client';

import { useTheme } from '@/hooks/use-theme';

export function ThemePreferences() {
  const { activeTheme, themeMode, setTheme, setThemeMode, resetTheme } = useTheme();
  return (
    <section>
      <p>
        {activeTheme} / {themeMode}
      </p>
      <button onClick={() => setTheme('classic')}>Classic</button>
      <button onClick={() => setThemeMode('auto')}>Automatic</button>
      <button onClick={resetTheme}>Reset</button>
    </section>
  );
}
```

The hook exposes availableThemes from the registry. A non-null preferredTheme selects manual mode and takes precedence over collectionTheme. In automatic mode the active theme follows collectionTheme or falls back to default. Calling setThemeMode('manual') pins the current theme. Switching to auto clears the preference. Reset clears both the preference and simulated context.

A future collection owner can call `setCollectionTheme(themeId)` in an effect and call `setCollectionTheme(null)` on cleanup. Keep that owner mounted for the lifetime of the collection. Neutral pages have no collection context.

### Persistence and rendering

Only the manual ID is stored as a JSON string under `omniguess.theme`. Absence means auto. Invalid or inaccessible storage falls back to automatic mode. Failed writes leave the in-memory selection usable. Collection changes alone never write preferences.

The server emits the default palette. A synchronous head script checks IDs against the registry before changing the root attribute. The hydration exception is scoped to the html element. Descendants retain normal checks. Zustand supplies the original server snapshot during hydration, then exposes the restored preference. For a future strict CSP, hash the exact emitted bootstrap script at build time or supply a request nonce. Refresh the hash whenever the registry changes.

## Accessibility and extension

Maintain 4.5:1 for normal text and 3:1 for large text, meaningful boundaries and focus indicators. Give each comparison a text label or recognizable icon with an accessible name. Keep keyboard focus visible. Test reduced motion, 320px widths and zoom. Pair bright actions with their dark foreground.

To add a theme, append a unique kebab-case ID, name and description to src/config/themes.ts. The union, validation, bootstrap allowlist and preview choices follow this registry. Add its palette variable and html selector to src/styles/themes.css. Keep feedback colors unchanged. Update the table above, check computed contrast across states, reload a manual choice, test automatic fallback and verify that the production preview returns 404.

## Component library

See [the component reference](COMPONENTS.md) for APIs, supported states and interaction conventions. The [development showcase](http://localhost:3000/dev/components) combines the primitives in a local signal monitor and exposes each component category. Check keyboard navigation, touch sizing, long content, reduced motion and all six palettes when changing shared controls.

## Shell, visual preferences and motion

The floating header uses the content width token, safe-area offsets, a solid fallback and a translucent surface where backdrop filtering is available. The compact layout applies below 64rem. Reserve the shell clearance when adding anchor targets. Keep the skip link first in the tab order.

The semantic background is the base. Ambient light uses a restrained radial mix of the glow token. The grid uses the grid token, a responsive cell size and a static edge mask. Particle color comes from the particle token. All decorative layers are fixed behind content and ignore pointer input. Keep disabled layers unmounted.

Use the palette button to switch between Automatic and any registered theme. Automatic follows the current collection context. An explicit Default choice pins the default palette. Resetting visual preferences preserves this distinction.

The visual store uses `omniguess.visual-preferences`. Its complete default JSON shape is shown below.

```json
{
  "particles": true,
  "grid": true,
  "glow": true,
  "reduceMotion": false
}
```

Invalid JSON, invalid field types and incomplete objects fall back to defaults. Denied storage leaves the current session interactive. Reset removes this key only. While the OS requests reduced motion, the switch is checked and disabled. The saved app preference takes effect again when the system request ends. The particles switch remembers the user's choice while rendering is suspended.

Use the entrances and interactions in src/config/animations.ts. Fade in, fade up, scale in, dialog and menu entrances affect opacity and transforms. Hover lifts an element slightly and press reduces scale. Read duration tokens through motionDuration in browser effects. Use the existing Base UI open and close transitions on actual dialogs. Avoid stacking entrance effects or remounting routes to replay motion. Reduced motion turns off particles, CSS transitions, decorative animations and Motion samples.

Inspect [the shell preview](http://localhost:3000/dev/shell) at phone and desktop widths. Check Tab and Shift+Tab around the fixed header, Escape recovery, scrolling inside short dialogs and the reduced-motion system override.
