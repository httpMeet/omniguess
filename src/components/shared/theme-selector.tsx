'use client';

import { Menu } from '@base-ui/react/menu';
import { Check, ChevronDown, Palette, Scan } from 'lucide-react';
import { useTheme } from '@/hooks/use-theme';
import { isThemeId } from '@/config/themes';
import { GameButton } from '@/components/shared/game-button';

export function ThemeSelector() {
  const { themeMode, activeTheme, availableThemes, setTheme, setThemeMode } = useTheme();
  const name = availableThemes.find((t) => t.id === activeTheme)?.name;
  const automatic = themeMode === 'auto';
  const item =
    'flex min-h-11 cursor-pointer items-center gap-3 rounded-md px-3 text-sm data-highlighted:bg-accent data-checked:text-highlight';
  return (
    <Menu.Root>
      <Menu.Trigger
        render={
          <GameButton
            variant="ghost"
            aria-label={`Theme: ${automatic ? 'Automatic, ' : ''}${name}`}
            className="min-w-11 px-2"
          />
        }
      >
        <Palette aria-hidden className="size-5 text-highlight" />
        <ChevronDown aria-hidden className="hidden size-3.5 sm:block" />
      </Menu.Trigger>
      <Menu.Portal>
        <Menu.Positioner sideOffset={20} align="end" collisionPadding={12} className="z-50">
          <Menu.Popup
            aria-label="Theme"
            className="shell-menu max-h-(--available-height) w-60 max-w-(--available-width) overflow-auto rounded-xl border border-panel-border bg-surface p-2 shadow-lg"
          >
            <div className="px-3 py-2 type-label text-muted-foreground">Theme</div>
            <Menu.RadioGroup
              value={automatic ? 'auto' : activeTheme}
              onValueChange={(value: unknown) => {
                if (value === 'auto') setThemeMode('auto');
                else if (isThemeId(value)) setTheme(value);
              }}
            >
              <Menu.RadioItem value="auto" closeOnClick className={item}>
                <Scan aria-hidden className="size-4 text-primary" /> Automatic
                <Menu.RadioItemIndicator className="ml-auto">
                  <Check size={16} />
                </Menu.RadioItemIndicator>
              </Menu.RadioItem>
              <Menu.Separator className="my-1 h-px bg-border" />
              {availableThemes.map((theme) => (
                <Menu.RadioItem key={theme.id} value={theme.id} closeOnClick className={item}>
                  <span
                    aria-hidden
                    className="size-3.5 rounded-full"
                    style={{ backgroundColor: `var(--palette-${theme.id})` }}
                  />
                  {theme.name}
                  <Menu.RadioItemIndicator className="ml-auto">
                    <Check size={16} />
                  </Menu.RadioItemIndicator>
                </Menu.RadioItem>
              ))}
            </Menu.RadioGroup>
          </Menu.Popup>
        </Menu.Positioner>
      </Menu.Portal>
    </Menu.Root>
  );
}
