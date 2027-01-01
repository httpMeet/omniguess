'use client';

import { useState, useEffect, type ReactNode } from 'react';
import {
  ArrowRight,
  Bookmark,
  Box,
  Check,
  Clock3,
  Compass,
  Copy,
  Crosshair,
  Database,
  Eye,
  Layers,
  Maximize2,
  Plus,
  Minus,
  RotateCcw,
  Search,
  Shield,
  Timer,
  Trash2,
  X,
  Zap,
} from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { IconButton } from '@/components/shared/icon-button';
import { GamePanel } from '@/components/shared/game-panel';
import { SelectionCard } from '@/components/shared/selection-card';
import { GameInput } from '@/components/shared/game-input';
import { StatusBadge, type StatusVariant } from '@/components/shared/status-badge';
import { GameProgress } from '@/components/shared/game-progress';
import { HintCard } from '@/components/shared/hint-card';
import { StatCard } from '@/components/shared/stat-card';
import { GameDialog } from '@/components/shared/game-dialog';
import { LoadingIndicator } from '@/components/shared/loading-indicator';
import { Skeleton } from '@/components/ui/skeleton';
import { SettingSwitch } from '@/components/ui/switch';
import { TooltipProvider } from '@/components/ui/tooltip';
import { useTheme } from '@/hooks/use-theme';
import { isThemeId } from '@/config/themes';
import { SignalSample } from './signal-sample';

const categories = [
  'Actions',
  'Containers',
  'Forms',
  'Feedback',
  'Hints',
  'Statistics',
  'Overlays',
];
const general: StatusVariant[] = [
  'default',
  'success',
  'warning',
  'information',
  'destructive',
  'locked',
];
const comparisons: StatusVariant[] = [
  'exact',
  'partial',
  'incorrect',
  'unknown',
  'higher',
  'lower',
];

function Section({ name, children }: { name: string; children: ReactNode }) {
  return (
    <section id={name.toLowerCase()} className="mt-section scroll-mt-6 space-y-5">
      <div className="flex items-center gap-3">
        <span className="type-label text-highlight">0{categories.indexOf(name) + 1}</span>
        <h2 className="type-h2">{name}</h2>
        <span className="h-px grow bg-border" />
      </div>
      {children}
    </section>
  );
}

function Header() {
  const { themeMode, activeTheme, setTheme, setThemeMode, availableThemes } = useTheme();
  return (
    <>
      <header className="flex flex-wrap items-center justify-between gap-3 border-b py-5">
        <div className="flex items-center gap-3">
          <Layers aria-hidden className="text-highlight" />
          <span className="font-display font-bold tracking-tight">OmniGuess</span>
          <span className="hidden border-l pl-3 type-label text-muted-foreground sm:block">
            Development
          </span>
        </div>
        <div className="flex min-w-0 flex-wrap items-center gap-2">
          <label className="flex min-h-11 items-center gap-2 rounded-lg border border-input bg-panel px-3 text-sm">
            <span className="size-2.5 rounded-full bg-primary" />
            <span className="sr-only">Theme</span>
            <select
              value={activeTheme}
              onChange={(e) => {
                if (isThemeId(e.target.value)) setTheme(e.target.value);
              }}
              className="min-h-10 bg-panel font-medium"
            >
              {availableThemes.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.name}
                </option>
              ))}
            </select>
          </label>
          <GameButton
            size="sm"
            variant="ghost"
            aria-pressed={themeMode === 'auto'}
            leadingIcon={themeMode === 'auto' ? <Check aria-hidden /> : <RotateCcw aria-hidden />}
            onClick={() => setThemeMode('auto')}
          >
            Auto
          </GameButton>
        </div>
      </header>
      <h1 className="mt-8 type-h1">
        Component library<span className="text-highlight">.</span>
      </h1>
      <nav
        aria-label="Component categories"
        className="mt-3 mb-6 flex flex-wrap gap-x-5 text-sm text-muted-foreground"
      >
        {categories.map((name) => (
          <a
            key={name}
            href={'#' + name.toLowerCase()}
            className="inline-flex min-h-11 items-center hover:text-highlight hover:underline"
          >
            {name}
          </a>
        ))}
      </nav>
    </>
  );
}

function Actions() {
  const [saved, setSaved] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('Choose a button to test it.');
  useEffect(() => {
    if (!busy) return;
    const timer = setTimeout(() => {
      setBusy(false);
      setMessage('Sample saved.');
    }, 1800);
    return () => clearTimeout(timer);
  }, [busy]);
  return (
    <Section name="Actions">
      <div className="grid gap-component lg:grid-cols-[1.6fr_1fr]">
        <GamePanel title="Buttons">
          <div className="flex flex-wrap items-center gap-3">
            {(['primary', 'secondary', 'outline', 'ghost', 'destructive'] as const).map((v) => (
              <GameButton
                key={v}
                variant={v}
                className="capitalize"
                leadingIcon={v === 'destructive' ? <Trash2 aria-hidden /> : undefined}
                trailingIcon={v === 'primary' ? <ArrowRight aria-hidden /> : undefined}
                onClick={() => setMessage('Activated ' + v + '.')}
              >
                {v}
              </GameButton>
            ))}
          </div>
          <div className="my-5 flex flex-wrap items-center gap-3 border-y py-4">
            {(['sm', 'md', 'lg'] as const).map((size, i) => (
              <GameButton
                key={size}
                size={size}
                variant="outline"
                onClick={() => setMessage('Size ' + size + '.')}
              >
                {['Small', 'Medium', 'Large'][i]}
              </GameButton>
            ))}
          </div>
          <div className="flex flex-wrap items-center gap-3">
            <GameButton
              loading={busy}
              onClick={() => {
                setBusy(true);
                setMessage('');
              }}
            >
              Save sample
            </GameButton>
            <GameButton disabled variant="secondary">
              Disabled
            </GameButton>
            <GameButton loading variant="outline">
              Syncing
            </GameButton>
          </div>
          <p role="status" className="mt-4 text-sm text-muted-foreground">
            {message}
          </p>
        </GamePanel>
        <GamePanel title="Icon buttons" description="Focus or hover an icon for its tooltip.">
          <div className="flex flex-wrap items-center gap-3">
            <IconButton
              size="sm"
              label="Locate"
              tooltip="Center the sample"
              icon={Crosshair}
              onClick={() => setMessage('Sample centered.')}
            />
            <IconButton
              active={saved}
              variant="outline"
              label="Bookmark"
              tooltip="Toggle bookmark"
              icon={Bookmark}
              onClick={() => setSaved(!saved)}
            />
            <IconButton
              size="lg"
              label="Inspect"
              tooltip="Inspect sample"
              icon={Eye}
              variant="outline"
              onClick={() => setMessage('Sample inspected.')}
            />
            <IconButton label="Copy" icon={Copy} disabled />
            <IconButton label="Sync" icon={Database} loading />
          </div>
          <div className="mt-6">
            <GameButton
              variant="secondary"
              fullWidth
              leadingIcon={<Bookmark aria-hidden />}
              onClick={() => setSaved(!saved)}
            >
              {saved ? 'Remove bookmark' : 'Bookmark sample'}
            </GameButton>
          </div>
        </GamePanel>
      </div>
    </Section>
  );
}

function Containers() {
  const [choice, setChoice] = useState('Survey');
  return (
    <Section name="Containers">
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
        {(['default', 'elevated', 'outlined', 'highlighted', 'hud'] as const).map((variant, i) => (
          <GamePanel
            key={variant}
            variant={variant}
            padding="sm"
            header={<Box className="mb-4 text-highlight" size={20} aria-hidden />}
            footer={<span className="type-label text-muted-foreground">Panel / 0{i + 1}</span>}
          >
            <p className="font-medium capitalize">{variant}</p>
          </GamePanel>
        ))}
      </div>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <SelectionCard
          title="Survey"
          icon={Compass}
          description="A wide field of view."
          selected={choice === 'Survey'}
          onClick={() => setChoice('Survey')}
        />
        <SelectionCard
          title="Focus"
          icon={Crosshair}
          badge={<StatusBadge variant="information">New</StatusBadge>}
          description="Inspect a single detail."
          selected={choice === 'Focus'}
          onClick={() => setChoice('Focus')}
        />
        <SelectionCard title="Vault" icon={Shield} description="Requires elevated access." locked />
        <SelectionCard title="Relay" icon={Zap} description="Currently offline." disabled />
      </div>
    </Section>
  );
}

function Forms() {
  const [query, setQuery] = useState('Orion');
  const [code, setCode] = useState('AB');
  const [labels, setLabels] = useState(true);
  return (
    <Section name="Forms">
      <div className="grid items-start gap-component md:grid-cols-2">
        <GamePanel title="Text fields">
          <div className="space-y-5">
            <GameInput
              label="Filter label"
              icon={Search}
              value={query}
              placeholder="Enter a label"
              onChange={(e) => setQuery(e.target.value)}
              action={<IconButton label="Clear filter" icon={X} onClick={() => setQuery('')} />}
            />
            <GameInput
              label="Channel code"
              value={code}
              onChange={(e) => setCode(e.target.value)}
              helper="Use three letters."
              error={/^[a-z]{3}$/i.test(code) ? undefined : 'Enter exactly three letters.'}
            />
            <GameInput label="Source" defaultValue="Local preview" disabled />
            <GameInput label="Index" placeholder="Indexing…" loading />
          </div>
        </GamePanel>
        <GamePanel title="Switches" description="Changes last until this preview reloads.">
          <div className="divide-y divide-border">
            <SettingSwitch
              label="Technical labels"
              description={labels ? 'Labels are on.' : 'Labels are off.'}
              checked={labels}
              onCheckedChange={setLabels}
            />
            <SettingSwitch label="Compact layout" description="Small switch example" size="sm" />
            <SettingSwitch
              label="Remote access"
              description="Unavailable in this sample"
              disabled
            />
          </div>
        </GamePanel>
      </div>
    </Section>
  );
}

function Feedback() {
  const [value, setValue] = useState(60);
  return (
    <Section name="Feedback">
      <div className="grid gap-component md:grid-cols-2">
        <GamePanel title="Status badges">
          <div className="flex flex-wrap gap-3">
            {general.map((v) => (
              <StatusBadge variant={v} key={v} />
            ))}
          </div>
          <h3 className="mt-6 mb-4 type-h3">Comparison badges</h3>
          <div className="flex flex-wrap gap-3">
            {comparisons.map((v) => (
              <StatusBadge variant={v} key={v} />
            ))}
          </div>
        </GamePanel>
        <GamePanel title="Progress">
          <div className="space-y-5">
            <GameProgress label="Standard" value={value} />
            <GameProgress label="Segmented" value={value} segmented />
            <div className="flex flex-wrap gap-3">
              <IconButton
                variant="outline"
                icon={Minus}
                label="Decrease"
                onClick={() => setValue(value - 10)}
              />
              <IconButton
                variant="outline"
                icon={Plus}
                label="Increase"
                onClick={() => setValue(value + 10)}
              />
              <span className="self-center font-mono text-sm">Raw {value}</span>
            </div>
            <details>
              <summary className="cursor-pointer py-3 text-sm">Boundary cases</summary>
              <div className="space-y-3">
                <GameProgress label="Zero maximum" value={5} max={0} />
                <GameProgress label="Invalid" value={NaN} />
                <GameProgress label="Negative" value={-20} />
                <GameProgress label="Above maximum" value={8} max={4} showPercentage={false} />
              </div>
            </details>
          </div>
        </GamePanel>
      </div>
    </Section>
  );
}

function Hints() {
  const [revealed, setRevealed] = useState(false);
  return (
    <Section name="Hints">
      <div className="grid gap-4 md:grid-cols-3">
        <HintCard title="First note" state="locked" requirement="Complete the sample review." />
        {revealed ? (
          <HintCard
            title="Second note"
            state="revealed"
            text="The marker sits beside the north gate."
          />
        ) : (
          <HintCard title="Second note" state="available" onReveal={() => setRevealed(true)} />
        )}
        <HintCard title="Third note" state="revealed" text="The archive is on the upper deck." />
      </div>
      <GameButton
        variant="outline"
        size="sm"
        onClick={() => setRevealed(false)}
        disabled={!revealed}
      >
        Reset notes
      </GameButton>
    </Section>
  );
}

function Overlays() {
  const [open, setOpen] = useState(false);
  const [long, setLong] = useState(false);
  const [confirmed, setConfirmed] = useState(false);
  return (
    <Section name="Overlays">
      <div className="grid gap-component md:grid-cols-2">
        <GamePanel title="Dialog">
          <SettingSwitch label="Use long content" checked={long} onCheckedChange={setLong} />
          <GameDialog
            open={open}
            onOpenChange={setOpen}
            trigger={<GameButton leadingIcon={<Maximize2 aria-hidden />}>Open dialog</GameButton>}
            title="Inspect sample"
            description="Review this local layout before confirming."
            primary={{
              label: 'Confirm',
              onClick: () => {
                setConfirmed(true);
                setOpen(false);
              },
            }}
            secondary={{ label: 'Cancel' }}
          >
            <p>This demonstration leaves your saved preferences unchanged.</p>
            {long && (
              <ol className="mt-4 space-y-4">
                {Array.from({ length: 24 }, (_, i) => (
                  <li key={i}>
                    Section {i + 1} · Check spacing, text wrapping and keyboard access.
                  </li>
                ))}
              </ol>
            )}
          </GameDialog>
          {confirmed && (
            <p role="status" className="mt-4">
              Sample confirmed.
            </p>
          )}
        </GamePanel>
        <GamePanel title="Loading">
          <div className="flex flex-wrap items-center gap-5 text-highlight">
            <LoadingIndicator size="sm" decorative />
            <LoadingIndicator decorative />
            <LoadingIndicator showText label="Loading preview…" />
          </div>
          <div className="mt-5 flex items-center gap-4">
            <Skeleton className="size-12 rounded-full" />
            <div className="grow space-y-3">
              <Skeleton className="h-3" />
              <Skeleton className="h-3 w-2/3" />
            </div>
          </div>
        </GamePanel>
      </div>
    </Section>
  );
}

function Showcase() {
  return (
    <TooltipProvider delay={250}>
      <main className="mx-auto w-full max-w-content px-page pb-section">
        <Header />
        <SignalSample />
        <Actions />
        <Containers />
        <Forms />
        <Feedback />
        <Hints />
        <Section name="Statistics">
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <StatCard label="Channels" value={7} icon={Layers} support="Currently visible" />
            <StatCard
              label="Total recorded observations across all monitoring stations"
              value={123456789}
              icon={Database}
            />
            <StatCard
              label="Coverage"
              value="94%"
              trend={{ direction: 'up', text: '4%' }}
              icon={Clock3}
            />
            <StatCard
              label="Elapsed time"
              value="01:28"
              icon={Timer}
              trend={{ direction: 'down', text: '12s' }}
            />
          </div>
        </Section>
        <Overlays />
      </main>
    </TooltipProvider>
  );
}

export default process.env.NODE_ENV === 'development' ? Showcase : () => null;
