'use client';

import Image from 'next/image';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useRef, useEffect, useState } from 'react';
import { UserRound } from 'lucide-react';
import { site } from '@/config/site';
import { ThemeSelector } from '@/components/shared/theme-selector';
import { SettingsDialog } from '@/components/shared/settings-dialog';
import { HowToPlayDialog } from '@/components/shared/how-to-play-dialog';
import { NavigationItems } from '@/components/layout/navigation-items';

export function FloatingNavbar() {
  const pathname = usePathname();
  const header = useRef<HTMLElement>(null);
  const [howToPlayOpen, setHowToPlayOpen] = useState(false);
  useEffect(() => {
    const node = header.current;
    function scroll() {
      node?.toggleAttribute('data-scrolled', window.scrollY > 12);
    }
    function revealFocus(event: FocusEvent) {
      const target = event.target;
      if (!(target instanceof HTMLElement) || !target.matches('#page-content :focus-visible'))
        return;
      if (node && target.getBoundingClientRect().top < node.getBoundingClientRect().bottom + 6) {
        target.scrollIntoView({ block: 'center', behavior: 'instant' });
      }
    }
    document.addEventListener('focusin', revealFocus);
    scroll();
    window.addEventListener('scroll', scroll, { passive: true });
    return () => {
      window.removeEventListener('scroll', scroll);
      document.removeEventListener('focusin', revealFocus);
    };
  }, []);
  return (
    <header
      ref={header}
      className="floating-bar fixed z-40 mx-auto flex max-w-content items-center justify-between gap-1 rounded-2xl border border-panel-border bg-surface p-2 pl-3 shadow-md transition-colors data-scrolled:border-input/60 data-scrolled:bg-surface data-scrolled:shadow-lg supports-backdrop-filter:bg-surface/90 supports-backdrop-filter:backdrop-blur-md sm:px-5 sm:py-3"
    >
      <Link
        href="/"
        aria-label={site.name + ' home'}
        className="flex min-h-11 items-center gap-2 rounded-lg font-display text-sm font-bold sm:text-lg"
      >
        <Image
          src="/icons/omniguess.svg"
          alt=""
          width={32}
          height={32}
          className="size-6 shrink-0 object-contain sm:size-8"
          unoptimized
          priority
        />
        {site.name}
      </Link>
      <NavigationItems pathname={pathname} onHowToPlay={() => setHowToPlayOpen(true)} />
      <div className="flex items-center sm:gap-1">
        <ThemeSelector />
        <SettingsDialog
          pathname={pathname}
          onHowToPlay={() => {
            // Defer opening so mobile navigation dialog closes cleanly first (no nested modal).
            window.setTimeout(() => setHowToPlayOpen(true), 0);
          }}
        />
        <span className="ml-2 hidden border-l pl-4 lg:block">
          <button
            type="button"
            disabled
            aria-label="Profile coming soon"
            className="grid size-11 cursor-not-allowed place-items-center rounded-full border bg-surface-elevated text-muted-foreground"
          >
            <UserRound aria-hidden size={19} />
          </button>
        </span>
      </div>
      <HowToPlayDialog open={howToPlayOpen} onOpenChange={setHowToPlayOpen} />
    </header>
  );
}
