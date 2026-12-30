import { useState } from 'react';
import { Activity, RotateCcw, SlidersHorizontal } from 'lucide-react';
import { GamePanel } from '@/components/shared/game-panel';
import { GameButton } from '@/components/shared/game-button';
import { GameProgress } from '@/components/shared/game-progress';
import { IconButton } from '@/components/shared/icon-button';
import { StatusBadge } from '@/components/shared/status-badge';

// Fixed illustration for the combined component example.
function Waveform({ level }: { level: number }) {
  return (
    <svg viewBox="0 0 500 190" aria-hidden className="w-full text-primary">
      <defs>
        <pattern id="divisions" width="25" height="25" patternUnits="userSpaceOnUse">
          <path d="M25 0H0V25" fill="none" stroke="var(--panel-border)" strokeWidth=".8" />
        </pattern>
      </defs>
      <rect y="10" width="500" height="170" fill="url(#divisions)" opacity=".6" />
      <path d="M0 95H500" stroke="currentColor" opacity=".4" strokeDasharray="3 5" />
      {Array.from({ length: 17 }, (_, i) => (
        <polyline
          key={i}
          fill="none"
          stroke="currentColor"
          strokeOpacity={i === 8 ? 1 : 0.32}
          strokeWidth={i === 8 ? 2 : 1}
          points={Array.from({ length: 251 }, (_, j) => {
            const x = j * 2;
            const amplitude = Math.exp(-(((x - 265) / 132) ** 2)) * level;
            const y = 95 + amplitude * Math.sin(x / 23 + i * 0.17) * Math.cos(x / 58 + i * 0.04);
            return x + ',' + y.toFixed(2);
          }).join(' ')}
        />
      ))}
      <path
        d="M1 22V10H13M487 10H499V22M1 168V180H13M487 180H499V168"
        fill="none"
        stroke="currentColor"
      />
    </svg>
  );
}

export function SignalSample() {
  const [level, setLevel] = useState(72);
  return (
    <GamePanel
      variant="hud"
      padding="lg"
      className="grid items-center gap-5 md:grid-cols-2 md:gap-12"
    >
      <div className="min-w-0">
        <div className="flex flex-wrap items-center gap-3">
          <span className="flex items-center gap-2 type-label text-highlight">
            <Activity size={16} aria-hidden /> Sample layout
          </span>
          <StatusBadge variant="success">Connected</StatusBadge>
        </div>
        <h2 className="mt-4 mb-5 type-h2">Signal monitor</h2>
        <GameProgress label="Signal strength" segmented value={level} />
        <div className="mt-6 flex flex-wrap gap-3">
          <GameButton
            leadingIcon={<SlidersHorizontal aria-hidden />}
            onClick={() => setLevel(level >= 96 ? 24 : level + 8)}
          >
            Adjust signal
          </GameButton>
          <IconButton
            icon={RotateCcw}
            label="Reset signal"
            tooltip="Restore 72%"
            variant="outline"
            onClick={() => setLevel(72)}
          />
        </div>
      </div>
      <div className="min-w-0">
        <Waveform level={level} />
        <div className="flex justify-between gap-1 font-mono text-xs text-muted-foreground">
          <span>CH / 01</span>
          <span>240 MHz</span>
        </div>
      </div>
    </GamePanel>
  );
}
