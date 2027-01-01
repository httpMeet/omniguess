import Link from 'next/link';
import { navigation } from '@/config/navigation';
import { cn } from '@/lib/utils';

export function NavigationItems({
  pathname,
  onNavigate,
  onHowToPlay,
}: {
  pathname: string;
  onNavigate?: () => void;
  onHowToPlay?: () => void;
}) {
  return (
    <nav aria-label="Main" className={cn('gap-1', onNavigate ? 'flex flex-col' : 'hidden lg:flex')}>
      {navigation.map(({ name, href, icon: Icon }) => {
        const isPlay = href === '/play';
        const isHowToPlay = name === 'How to Play';
        const active = isPlay
          ? pathname === '/play' || pathname.startsWith('/play/')
          : pathname === href;
        const classes = 'flex items-center gap-2 min-h-11 px-3 text-sm font-medium rounded-lg';

        if (href) {
          return (
            <Link
              key={name}
              href={href}
              aria-current={active ? 'page' : undefined}
              onNavigate={() => {
                onNavigate?.();
                if (pathname === href) window.scrollTo(0, 0);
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
          );
        }

        if (isHowToPlay && onHowToPlay) {
          return (
            <button
              key={name}
              type="button"
              onClick={() => {
                onNavigate?.();
                onHowToPlay();
              }}
              className={cn(classes, 'cursor-pointer hover:bg-accent')}
            >
              <Icon aria-hidden size={16} />
              {name}
            </button>
          );
        }

        return (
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
