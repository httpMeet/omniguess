'use client';

import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { useRouter } from 'next/navigation';
import { motion } from 'motion/react';
import { ArrowRight } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { motionDuration } from '@/config/animations';
import { useTheme } from '@/hooks/use-theme';
import { motionIsReduced, useVisualPreferences } from '@/hooks/use-visual-preferences';
import { InteractiveDial } from '@/features/home/components/interactive-dial';
import styles from './home.module.css';

export function HomeScreen({ dial }: { dial: ReactNode }) {
  const router = useRouter();
  const { setCollectionTheme } = useTheme();
  const { reduced } = useVisualPreferences();
  const [activating, setActivating] = useState(false);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    setCollectionTheme(null);
    router.prefetch('/play');
  }, [router, setCollectionTheme]);

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    };
  }, []);

  const handlePlay = useCallback(() => {
    if (activating) return;
    if (reduced || motionIsReduced()) {
      router.push('/play');
      return;
    }
    setActivating(true);
    const delay = Math.min(motionDuration('slow') * 1000, 380);
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null;
      router.push('/play');
      setActivating(false);
    }, delay);
  }, [activating, reduced, router]);

  return (
    <main className={styles.home} data-view="home">
      <motion.section
        aria-label="OmniGuess home"
        className={styles.hero}
        initial={reduced ? false : { opacity: 0, y: 8 }}
        animate={
          activating && !reduced
            ? { opacity: 0, scale: 0.96, y: -6 }
            : { opacity: 1, scale: 1, y: 0 }
        }
        transition={
          reduced
            ? { duration: 0 }
            : activating
              ? { duration: 0.3, delay: 0.06, ease: [0.4, 0, 1, 1] }
              : { duration: 0.24, ease: [0.2, 0, 0, 1] }
        }
      >
        <h1 className={styles.title}>
          It&apos;s <span>Guessing</span> Time!
        </h1>
        <p className={styles.description}>
          Choose your era. Decode the clues. <span>Guess the alien.</span>
        </p>
        <InteractiveDial activating={activating} onPlay={handlePlay} reduced={reduced}>
          {dial}
        </InteractiveDial>
        <GameButton
          className={styles.play}
          size="lg"
          trailingIcon={<ArrowRight aria-hidden className="size-5" />}
          disabled={activating}
          onClick={handlePlay}
        >
          Play Now
        </GameButton>
        <p className="mt-3 type-body-sm text-muted-foreground">No sign-up required</p>
      </motion.section>
    </main>
  );
}
