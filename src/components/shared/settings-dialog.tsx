'use client';

import { useState, useRef } from 'react';
import { Menu, Settings2, UserRound, RotateCcw } from 'lucide-react';
import { GameDialog } from '@/components/shared/game-dialog';
import { GameButton } from '@/components/shared/game-button';
import { SettingSwitch } from '@/components/ui/switch';
import { NavigationItems } from '@/components/layout/navigation-items';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';

function VisualSettings() {
  const { preferences, update, reset, systemReduced, reduced } = useVisualPreferences();
  return (
    <div className="divide-y divide-border">
      <SettingSwitch
        label="Background particles"
        description={
          reduced ? 'Paused while motion is reduced.' : 'Slowly drifting points of light.'
        }
        checked={preferences.particles}
        onCheckedChange={(v) => update('particles', v)}
      />
      <SettingSwitch
        label="Background grid"
        description="Show fine grid lines behind content."
        checked={preferences.grid}
        onCheckedChange={(v) => update('grid', v)}
      />
      <SettingSwitch
        label="Ambient glow"
        description="Add soft lighting in the theme color."
        checked={preferences.glow}
        onCheckedChange={(v) => update('glow', v)}
      />
      <SettingSwitch
        label="Reduce motion"
        description={
          systemReduced
            ? 'Enabled by your operating system.'
            : 'Pause particles and minimize transitions.'
        }
        disabled={systemReduced}
        checked={reduced}
        onCheckedChange={(v) => update('reduceMotion', v)}
      />
      <div className="pt-3">
        <GameButton variant="ghost" leadingIcon={<RotateCcw aria-hidden />} onClick={reset}>
          Reset visual preferences
        </GameButton>
      </div>
    </div>
  );
}

export function SettingsDialog({
  pathname,
  onHowToPlay,
}: {
  pathname: string;
  onHowToPlay?: () => void;
}) {
  const [open, setOpen] = useState(false);
  const [menu, setMenu] = useState(false);
  const settings = useRef<HTMLDivElement>(null);
  function change(next: boolean) {
    if (next) setMenu(!window.matchMedia('(min-width:64rem)').matches);
    setOpen(next);
  }
  return (
    <GameDialog
      open={open}
      onOpenChange={change}
      trigger={
        <GameButton variant="ghost" className="size-11 p-0">
          <span className="lg:hidden">
            <Menu aria-hidden className="size-5" />
            <span className="sr-only">Open menu</span>
          </span>
          <span className="hidden lg:block">
            <Settings2 aria-hidden className="size-5" />
            <span className="sr-only">Settings</span>
          </span>
        </GameButton>
      }
      title={menu ? 'Navigation' : 'Visual settings'}
      description={
        menu
          ? 'Browse OmniGuess or adjust your display.'
          : 'Changes apply immediately on this device.'
      }
      primary={{ label: menu ? 'Close menu' : 'Done', onClick: () => change(false) }}
    >
      {menu ? (
        <div className="space-y-3">
          <NavigationItems
            pathname={pathname}
            onNavigate={() => change(false)}
            onHowToPlay={onHowToPlay}
          />
          <div className="border-t pt-3">
            <GameButton
              fullWidth
              variant="outline"
              leadingIcon={<Settings2 aria-hidden />}
              onClick={() => {
                setMenu(false);
                requestAnimationFrame(() =>
                  settings.current?.querySelector<HTMLElement>('[role="switch"]')?.focus(),
                );
              }}
            >
              Settings
            </GameButton>
            <p className="flex min-h-11 items-center gap-2 px-3 text-muted-foreground">
              <UserRound size={16} aria-hidden />
              Profile<span className="ml-auto text-xs">Coming soon</span>
            </p>
          </div>
        </div>
      ) : (
        <div ref={settings} aria-label="Visual preferences" role="group">
          <VisualSettings />
        </div>
      )}
    </GameDialog>
  );
}
