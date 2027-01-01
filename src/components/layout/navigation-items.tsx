import { useHomeFlow } from '@/components/layout/home-flow';
import Link from 'next/link';
import { navigation } from '@/config/navigation';
import { cn } from '@/lib/utils';

export function NavigationItems({
  pathname,
  onNavigate,
}: {
  pathname: string;
  onNavigate?: () => void;
}) {
  const { screen, play, home } = useHomeFlow();
  return (
    <nav aria-label="Main" className={cn('gap-1', onNavigate ? 'flex flex-col' : 'hidden lg:flex')}>
      {navigation.map(({ name, href, icon: Icon }) => {
        const isPlay = name === 'Play';
        const active = pathname === href && (isPlay ? screen !== 'home' : screen === 'home');
        const classes = 'flex items-center gap-2 min-h-11 px-3 text-sm font-medium rounded-lg';
        return href ? (
          <Link
            key={name}
            href={href}
            aria-current={active ? 'page' : undefined}
            onNavigate={(event) => {
              if (pathname === href) event.preventDefault();
              onNavigate?.();
              if (isPlay) {
                play();
                if (pathname === href && screen === 'mode') window.scrollTo(0, 0);
              } else {
                home();
                if (pathname === href) window.scrollTo(0, 0);
              }
            }}
            className={cn(
              classes,
              'hover:bg-accent aria-[current=page]:bg-glow-subtle aria-[current=page]:text-highlight',
            )}
          >
            <Icon aria-hidden size={16} />
            {name}
            {active && <span aria-hidden className="size-1.5 rounded-full bg-primary" />}
          </Link>
        ) : (
          <button
            key={name}
            type="button"
            disabled
            className={cn(classes, 'cursor-not-allowed text-muted-foreground')}
          >
            <Icon aria-hidden size={16} />
            {name}
            <span className={onNavigate ? 'ml-auto text-xs' : 'sr-only'}>Coming soon</span>
          </button>
        );
      })}
    </nav>
  );
}
