'use client';

import { useEffect, useState } from 'react';
import { Clock, Info } from 'lucide-react';
import { Tooltip, TooltipContent, TooltipProvider, TooltipTrigger } from '@/components/ui/tooltip';
import { formatUtcCountdown, getMsUntilNextUtcMidnight } from '@/features/game/utils/utc-countdown';

export function DailyResetCountdown() {
  const [remaining, setRemaining] = useState<string | null>(null);

  useEffect(() => {
    function sync() {
      setRemaining(formatUtcCountdown(getMsUntilNextUtcMidnight(new Date())));
    }

    sync();
    const interval = window.setInterval(sync, 1000);
    document.addEventListener('visibilitychange', sync);

    return () => {
      window.clearInterval(interval);
      document.removeEventListener('visibilitychange', sync);
    };
  }, []);

  return (
    <TooltipProvider delay={200}>
      <div
        className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-border bg-background-elevated px-3 py-1.5"
        aria-live="off"
      >
        <span className="flex items-center gap-1.5 type-caption text-muted-foreground">
          <Clock aria-hidden className="size-3.5 text-highlight" />
          Next challenge in
          <Tooltip>
            <TooltipTrigger
              render={
                <button
                  type="button"
                  aria-label="Daily challenge reset schedule"
                  className="inline-flex size-4 items-center justify-center rounded-full text-muted-foreground transition-colors hover:text-foreground focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring"
                >
                  <Info aria-hidden className="size-3" />
                </button>
              }
            />
            <TooltipContent side="top">Resets daily at 00:00 UTC.</TooltipContent>
          </Tooltip>
        </span>
        <span className="font-mono text-sm font-semibold tracking-wider text-highlight tabular-nums">
          {remaining ?? '--:--:--'}
        </span>
      </div>
    </TooltipProvider>
  );
}
