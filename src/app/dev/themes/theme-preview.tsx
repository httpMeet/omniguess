'use client';

import { useEffect } from 'react';
import { Check, Layers, RotateCcw } from 'lucide-react';
import { isThemeId } from '@/config/themes';
import { useTheme } from '@/hooks/use-theme';

const palettes = [
  [
    'Base colors',
    'background',
    'background-elevated',
    'surface',
    'surface-elevated',
    'foreground',
    'muted-foreground',
  ],
  [
    'Interface',
    'primary',
    'primary-foreground',
    'secondary',
    'secondary-foreground',
    'accent',
    'accent-foreground',
    'border',
    'input',
    'ring',
  ],
  ['Status', 'success', 'warning', 'information', 'destructive'],
  [
    'Gaming',
    'glow',
    'glow-subtle',
    'glow-strong',
    'grid',
    'particle',
    'panel',
    'panel-border',
    'highlight',
  ],
  [
    'Comparison',
    'match-exact',
    'match-partial',
    'match-incorrect',
    'attribute-unknown',
    'attribute-higher',
    'attribute-lower',
  ],
];
const typography = [
  ['type-display', 'OmniGuess'],
  ['type-h1', 'Heading 1'],
  ['type-h2', 'Heading 2'],
  ['type-h3', 'Heading 3'],
  ['type-body-lg', 'Large body text'],
  ['type-body', 'Standard body text'],
  ['type-body-sm', 'Small body text'],
  ['type-caption', 'Caption'],
  ['type-label', 'Technical label'],
  ['type-score', '12,480'],
];

function ThemePreview() {
  const {
    activeTheme,
    themeMode,
    availableThemes,
    setTheme,
    setThemeMode,
    collectionTheme,
    setCollectionTheme,
    resetTheme,
  } = useTheme();
  useEffect(() => () => setCollectionTheme(null), [setCollectionTheme]);
  const active = availableThemes.find((theme) => theme.id === activeTheme);
  return (
    <main className="mx-auto w-full max-w-content px-page pb-section">
      <header className="flex items-center justify-between gap-2 border-b py-6">
        <span className="flex items-center gap-2 font-display font-bold">
          <Layers className="text-highlight" /> OmniGuess
        </span>
        <span className="type-label text-muted-foreground">Dev preview</span>
      </header>
      <div className="my-5 flex flex-wrap items-center justify-between gap-4 sm:my-8">
        <h1 className="type-h1 max-sm:text-2xl">Theme studio</h1>
        <button
          onClick={resetTheme}
          className="flex min-h-11 items-center gap-2 rounded-lg border border-input px-2 text-sm hover:bg-accent sm:px-4"
        >
          <RotateCcw size={16} /> Reset
        </button>
      </div>
      <div className="grid gap-component lg:grid-cols-[1fr_1.25fr]">
        <section className="rounded-xl border bg-panel p-component">
          <div className="mb-5 flex flex-wrap items-center justify-between gap-3">
            <h2 className="type-h3 max-sm:text-base">Theme mode</h2>
            <div className="flex rounded-lg bg-background p-1">
              {(['auto', 'manual'] as const).map((mode) => (
                <button
                  key={mode}
                  aria-pressed={themeMode === mode}
                  onClick={() => setThemeMode(mode)}
                  className="min-h-10 rounded-md px-2 text-sm font-medium capitalize underline-offset-4 aria-pressed:bg-secondary aria-pressed:text-secondary-foreground aria-pressed:underline sm:px-4"
                >
                  {mode}
                </button>
              ))}
            </div>
          </div>
          <div className="grid grid-cols-2 gap-2 sm:gap-3">
            {availableThemes.map(({ id, name }) => (
              <button
                key={id}
                data-choice={id}
                onClick={() => setTheme(id)}
                aria-pressed={activeTheme === id}
                className="flex min-h-12 items-center gap-1 rounded-lg border border-input bg-background-elevated px-2 text-xs hover:bg-accent aria-pressed:border-ring aria-pressed:bg-surface-elevated sm:gap-2 sm:px-3 sm:text-sm"
              >
                <span
                  className="size-3 shrink-0 rounded-full"
                  style={{ backgroundColor: `var(--palette-${id})` }}
                />
                {name}
                {activeTheme === id && (
                  <Check size={16} className="ml-auto shrink-0 text-highlight" />
                )}
              </button>
            ))}
          </div>
          <label className="mt-4 block text-sm text-muted-foreground">
            Simulated collection
            <select
              value={collectionTheme ?? ''}
              onChange={(event) => {
                const id = event.target.value;
                setCollectionTheme(isThemeId(id) ? id : null);
              }}
              className="mt-2 block min-h-11 w-full rounded-lg border border-input bg-background px-3 text-foreground"
            >
              <option value="">None · neutral page</option>
              {availableThemes.map(({ id, name }) => (
                <option key={id} value={id}>
                  {name}
                </option>
              ))}
            </select>
          </label>
        </section>
        <section
          aria-live="polite"
          className="flex flex-col justify-between gap-6 overflow-hidden rounded-xl border border-panel-border bg-background-elevated p-6 sm:p-8"
        >
          <p className="flex items-center gap-2 type-label text-highlight">
            <span className="size-2 rounded-full bg-primary shadow-highlight" /> Active theme /{' '}
            {themeMode}
          </p>
          <div>
            <h2 className="type-display text-[clamp(1.6rem,3.4vw,3rem)]">{active?.name}</h2>
            <p className="mt-2 text-muted-foreground">{active?.description}</p>
          </div>
          <div className="grid grid-cols-2 gap-2 text-center text-sm font-semibold">
            <span className="rounded-md bg-primary py-3 text-primary-foreground">Primary</span>
            <span className="rounded-md bg-secondary py-3 text-secondary-foreground">
              Secondary
            </span>
            <span className="rounded-md border bg-background py-3">Background</span>
            <span className="rounded-md border bg-surface py-3">Surface</span>
          </div>
        </section>
      </div>
      <h2 className="mt-section border-b pb-4 type-h2">Color tokens</h2>
      {palettes.map(([title, ...colors]) => (
        <section key={title} className="mt-7">
          <h3 className="mb-4 type-h3">{title}</h3>
          <ul className="grid grid-cols-2 gap-3 sm:grid-cols-4 lg:grid-cols-6">
            {colors.map((color) => (
              <li key={color} className="min-w-0">
                <div
                  className="mb-2 h-16 rounded-lg border"
                  style={{ backgroundColor: `var(--${color})` }}
                />
                <code className="text-xs wrap-anywhere text-muted-foreground">{color}</code>
              </li>
            ))}
          </ul>
        </section>
      ))}
      <h2 className="mt-section type-h2">Typography</h2>
      {typography.map(([token, sample]) => (
        <div key={token} className="grid items-center gap-2 border-b py-5 sm:grid-cols-[12rem_1fr]">
          <code className="text-sm text-muted-foreground">{token}</code>
          <span className={token}>{sample}</span>
        </div>
      ))}
      <h2 className="mt-section type-h2">Corners and elevation</h2>
      <div className="mt-5 grid gap-6 sm:grid-cols-3 lg:grid-cols-4">
        {[
          'rounded-panel',
          'rounded-sm',
          'rounded-md',
          'rounded-lg',
          'rounded-pill',
          'shadow-sm',
          'shadow-md',
          'shadow-lg',
          'shadow-glow',
          'shadow-interactive',
          'shadow-highlight',
        ].map((token) => (
          <code
            key={token}
            className={`border bg-surface-elevated p-5 text-center text-sm ${token}`}
          >
            {token}
          </code>
        ))}
        <button
          className="rounded-lg bg-primary p-4 font-medium text-primary-foreground transition-colors duration-(--duration-fast) ease-interface hover:bg-highlight"
          onClick={() => window.scrollTo(0, 0)}
        >
          Focus test · Back to top
        </button>
      </div>
    </main>
  );
}

export default process.env.NODE_ENV === 'development' ? ThemePreview : () => null;
