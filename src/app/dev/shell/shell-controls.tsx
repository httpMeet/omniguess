'use client';

import { useState } from 'react';
import { motion } from 'motion/react';
import { Activity, Layers, RotateCcw } from 'lucide-react';

import { GamePanel } from '@/components/shared/game-panel';
import { GameButton } from '@/components/shared/game-button';

import { StatusBadge } from '@/components/shared/status-badge';
import { PageEntrance } from '@/components/layout/page-entrance';
import { entrances, interactions } from '@/config/animations';
import { useTheme } from '@/hooks/use-theme';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';

function ShellControls() {
  const [revision, replay] = useState(0);
  const { activeTheme, availableThemes, themeMode } = useTheme();
  const { preferences, reduced } = useVisualPreferences();
  const active = availableThemes.find((t) => t.id === activeTheme);
  return (
    <>
      <GamePanel variant="hud" padding="lg" className="my-8 grid items-center gap-6 sm:grid-cols-2">
        <div>
          <p className="mb-3 flex items-center gap-2 type-label text-highlight">
            <Layers size={16} aria-hidden />
            {themeMode} theme
          </p>
          <h2 className="type-h2">{active?.name}</h2>
          <p className="mt-2 text-muted-foreground">{active?.description}</p>
        </div>
        <dl className="grid gap-3">
          {Object.entries({
            Grid: preferences.grid,
            Glow: preferences.glow,
            Particles: preferences.particles && !reduced,
            'Reduced motion': reduced,
          }).map(([name, on]) => (
            <div className="flex items-center justify-between gap-2" key={name}>
              <dt>{name}</dt>
              <dd>
                <StatusBadge variant={on ? 'success' : 'default'}>{on ? 'On' : 'Off'}</StatusBadge>
              </dd>
            </div>
          ))}
        </dl>
      </GamePanel>
      <div className="mb-5 flex flex-wrap items-center justify-between gap-4">
        <h2 className="type-h2">Motion samples</h2>
        <GameButton
          onClick={() => replay((n) => n + 1)}
          leadingIcon={<RotateCcw aria-hidden />}
          disabled={reduced}
        >
          Replay
        </GameButton>
      </div>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {Object.keys(entrances).map((key) => (
          <GamePanel key={key} padding="lg">
            <PageEntrance key={revision} preset={key as keyof typeof entrances}>
              <Activity className="mb-3 text-highlight" aria-hidden />
              <code>{key}</code>
            </PageEntrance>
          </GamePanel>
        ))}
        <motion.button
          type="button"
          className="min-h-20 rounded-xl border border-input bg-panel p-5 text-highlight"
          whileHover={reduced ? undefined : interactions.hover}
          whileTap={reduced ? undefined : interactions.press}
          onClick={() => replay((n) => n + 1)}
        >
          Hover or press to replay
        </motion.button>
      </div>
    </>
  );
}

export default process.env.NODE_ENV === 'development' ? ShellControls : () => null;
