'use client';

import { useEffect, useRef, useState } from 'react';
import { Accordion } from '@base-ui/react/accordion';
import { ChevronDown, Compass, Gamepad2, Layers, Lightbulb, Timer } from 'lucide-react';
import { GameDialog } from '@/components/shared/game-dialog';
import { StatusBadge, type StatusVariant } from '@/components/shared/status-badge';

const feedbackLegend: readonly { variant: StatusVariant; label: string; description: string }[] = [
  { variant: 'exact', label: 'Exact', description: 'The attribute matches.' },
  { variant: 'partial', label: 'Partial', description: 'Some attribute values match.' },
  { variant: 'incorrect', label: 'Incorrect', description: 'The attribute does not match.' },
  { variant: 'higher', label: 'Higher', description: 'The mystery alien has a higher value.' },
  { variant: 'lower', label: 'Lower', description: 'The mystery alien has a lower value.' },
  {
    variant: 'unknown',
    label: 'Unknown',
    description: 'Reliable comparison data is unavailable.',
  },
];

const gettingStartedSteps = [
  'Choose your collection.',
  'Select a game mode.',
  'Enter an alien name.',
  'Compare the attributes.',
  'Identify the mystery alien within 10 attempts.',
] as const;

const DEFAULT_SECTION = ['getting-started'];

const panelClass =
  'h-(--accordion-panel-height) overflow-hidden transition-[height,opacity] duration-(--duration-normal) ease-interface data-ending-style:h-0 data-ending-style:opacity-0 data-starting-style:h-0 data-starting-style:opacity-0';

const triggerClass =
  'group flex min-h-11 w-full cursor-pointer items-center justify-between gap-3 py-2 text-left font-heading text-sm font-semibold text-foreground transition-colors duration-(--duration-fast) hover:text-highlight focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring';

const chevronClass =
  'size-4 shrink-0 text-muted-foreground transition-transform duration-(--duration-normal) ease-interface group-data-panel-open:rotate-180';

export function HowToPlayDialog({
  open,
  onOpenChange,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const [expanded, setExpanded] = useState<string[]>(DEFAULT_SECTION);
  const [prevOpen, setPrevOpen] = useState(open);
  const bodyRef = useRef<HTMLDivElement>(null);

  if (open !== prevOpen) {
    setPrevOpen(open);
    if (open) setExpanded(DEFAULT_SECTION);
  }

  useEffect(() => {
    if (!open) return;
    const frame = requestAnimationFrame(() => {
      const scrollable = bodyRef.current?.parentElement;
      if (scrollable) scrollable.scrollTop = 0;
    });
    return () => cancelAnimationFrame(frame);
  }, [open]);

  function handleOpenChange(next: boolean) {
    if (next) setExpanded(DEFAULT_SECTION);
    onOpenChange(next);
  }

  return (
    <GameDialog
      open={open}
      onOpenChange={handleOpenChange}
      title="How to Play"
      description="Decode attribute clues and identify the mystery alien."
      primary={{ label: 'Got it', onClick: () => handleOpenChange(false) }}
    >
      <div ref={bodyRef}>
        <Accordion.Root
          value={expanded}
          onValueChange={(next) => setExpanded(next)}
          className="divide-y divide-border text-left type-body-sm"
        >
          <Accordion.Item value="getting-started" className="py-1">
            <Accordion.Header>
              <Accordion.Trigger className={triggerClass}>
                <span className="flex items-center gap-2">
                  <Compass aria-hidden className="size-4 text-highlight" />
                  Getting Started
                </span>
                <ChevronDown aria-hidden className={chevronClass} />
              </Accordion.Trigger>
            </Accordion.Header>
            <Accordion.Panel className={panelClass}>
              <div className="pb-3 text-muted-foreground">
                <ol className="list-inside list-decimal space-y-1.5 pl-1">
                  {gettingStartedSteps.map((step) => (
                    <li key={step}>{step}</li>
                  ))}
                </ol>
              </div>
            </Accordion.Panel>
          </Accordion.Item>

          <Accordion.Item value="understanding-feedback" className="py-1">
            <Accordion.Header>
              <Accordion.Trigger className={triggerClass}>
                <span className="flex items-center gap-2">
                  <Layers aria-hidden className="size-4 text-highlight" />
                  Understanding Feedback
                </span>
                <ChevronDown aria-hidden className={chevronClass} />
              </Accordion.Trigger>
            </Accordion.Header>
            <Accordion.Panel className={panelClass}>
              <div className="pb-3">
                <ul className="space-y-2 pl-1">
                  {feedbackLegend.map((item) => (
                    <li key={item.variant} className="flex flex-wrap items-center gap-x-3 gap-y-1">
                      <StatusBadge variant={item.variant} className="min-w-24 justify-start">
                        {item.label}
                      </StatusBadge>
                      <span className="flex-1 text-muted-foreground">{item.description}</span>
                    </li>
                  ))}
                </ul>
              </div>
            </Accordion.Panel>
          </Accordion.Item>

          <Accordion.Item value="progressive-hints" className="py-1">
            <Accordion.Header>
              <Accordion.Trigger className={triggerClass}>
                <span className="flex items-center gap-2">
                  <Lightbulb aria-hidden className="size-4 text-highlight" />
                  Progressive Hints
                </span>
                <ChevronDown aria-hidden className={chevronClass} />
              </Accordion.Trigger>
            </Accordion.Header>
            <Accordion.Panel className={panelClass}>
              <div className="pb-3 text-muted-foreground">
                <ul className="list-inside list-disc space-y-1.5 pl-1">
                  <li>After 3 incorrect guesses, a small hint becomes available.</li>
                  <li>After 5 incorrect guesses, a detailed hint becomes available.</li>
                </ul>
                <p className="mt-2 pl-1">Hints are optional and never required to play.</p>
              </div>
            </Accordion.Panel>
          </Accordion.Item>

          <Accordion.Item value="game-modes" className="py-1">
            <Accordion.Header>
              <Accordion.Trigger className={triggerClass}>
                <span className="flex items-center gap-2">
                  <Gamepad2 aria-hidden className="size-4 text-highlight" />
                  Game Modes
                </span>
                <ChevronDown aria-hidden className={chevronClass} />
              </Accordion.Trigger>
            </Accordion.Header>
            <Accordion.Panel className={panelClass}>
              <div className="space-y-2 pb-3 pl-1 text-muted-foreground">
                <p>
                  <strong className="font-medium text-foreground">Daily Challenge:</strong> One
                  mystery alien per collection each day (resets at midnight UTC). Same challenge for
                  every player in that collection.
                </p>
                <p>
                  <strong className="font-medium text-foreground">Unlimited Mode:</strong> Random
                  mystery alien each round with instant replay. Does not affect daily streaks or
                  global rankings.
                </p>
              </div>
            </Accordion.Panel>
          </Accordion.Item>

          <Accordion.Item value="stopwatch-and-rankings" className="py-1">
            <Accordion.Header>
              <Accordion.Trigger className={triggerClass}>
                <span className="flex items-center gap-2">
                  <Timer aria-hidden className="size-4 text-highlight" />
                  Stopwatch and Rankings
                </span>
                <ChevronDown aria-hidden className={chevronClass} />
              </Accordion.Trigger>
            </Accordion.Header>
            <Accordion.Panel className={panelClass}>
              <div className="space-y-2 pb-3 pl-1 text-muted-foreground">
                <p>
                  Completion time is recorded upward with a stopwatch — there is no countdown timer
                  or forced timeout.
                </p>
                <p>
                  Global daily rankings are planned for signed-in players in a future update. Guests
                  have local rankings and personal statistics on their device.
                </p>
              </div>
            </Accordion.Panel>
          </Accordion.Item>
        </Accordion.Root>
      </div>
    </GameDialog>
  );
}
