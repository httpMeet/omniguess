'use client';

import { useEffect, useRef, type ReactNode } from 'react';
import { ArrowLeft, ArrowRight } from 'lucide-react';
import { PageEntrance } from '@/components/layout/page-entrance';
import { GameButton } from '@/components/shared/game-button';
import { motionDuration } from '@/config/animations';
import { useHomeFlow } from '@/components/layout/home-flow';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';
import { InteractiveDial } from '@/features/home/components/interactive-dial';
import styles from './home.module.css';

export function HomeScreen({ dial }: { dial: ReactNode }) {
  const { screen, play, home, finish } = useHomeFlow();
  const { reduced } = useVisualPreferences();
  const heading = useRef<HTMLHeadingElement>(null);
  const previous = useRef(screen);
  const activating = screen === 'activating';

  useEffect(() => {
    if (!activating) return;
    const timer = window.setTimeout(finish, reduced ? 0 : motionDuration('slow') * 1000);
    return () => window.clearTimeout(timer);
  }, [activating, finish, reduced]);

  useEffect(() => {
    if (previous.current !== screen && !activating) {
      const frame = requestAnimationFrame(() => {
        heading.current?.focus({ preventScroll: true });
        window.scrollTo(0, 0);
      });
      previous.current = screen;
      return () => cancelAnimationFrame(frame);
    }
    previous.current = screen;
  }, [screen, activating]);

  return (
    <main className={styles.home}>
      {screen === 'collection' ? (
        <PageEntrance key="collection" className={styles.placeholder}>
          <h1 ref={heading} tabIndex={-1} className="type-display">
            Choose Your Collection
          </h1>
          <GameButton
            size="lg"
            variant="outline"
            leadingIcon={<ArrowLeft aria-hidden />}
            onClick={home}
          >
            Back
          </GameButton>
        </PageEntrance>
      ) : (
        <PageEntrance key="home" className={styles.hero}>
          <h1 ref={heading} tabIndex={-1} className={styles.title}>
            It&apos;s <span>Guessing</span> Time!
          </h1>
          <p className={styles.description}>
            Choose your era. Decode the clues. <span>Guess the alien.</span>
          </p>
          <InteractiveDial activating={activating} onPlay={play} reduced={reduced}>
            {dial}
          </InteractiveDial>
          <GameButton
            className={styles.play}
            size="lg"
            trailingIcon={<ArrowRight aria-hidden className="size-5" />}
            disabled={activating}
            onClick={play}
          >
            Play Now
          </GameButton>
          <p className="mt-3 type-body-sm text-muted-foreground">No sign-up required</p>
        </PageEntrance>
      )}
    </main>
  );
}
