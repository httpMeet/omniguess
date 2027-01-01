'use client';

import { useCallback, useEffect, useRef } from 'react';
import { useRouter } from 'next/navigation';
import { motion } from 'motion/react';
import { ArrowLeft, Calendar, Infinity as InfinityIcon } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { StatusBadge } from '@/components/shared/status-badge';
import { CollectionArtwork } from '@/features/home/components/artwork/collection-artwork';
import type { GameModeConfig } from '@/features/game/config/game-rules';
import { useTheme } from '@/hooks/use-theme';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';
import type { CollectionDefinition } from '@/features/home/types/collection';
import styles from './game-mode.module.css';

export function GameplayPlaceholder({
  collection,
  mode,
}: {
  collection: CollectionDefinition;
  mode: GameModeConfig;
}) {
  const router = useRouter();
  const { setCollectionTheme } = useTheme();
  const { reduced } = useVisualPreferences();
  const headingRef = useRef<HTMLHeadingElement>(null);

  useEffect(() => {
    setCollectionTheme(collection.themeId);
    const frame = requestAnimationFrame(() => {
      headingRef.current?.focus({ preventScroll: true });
      window.scrollTo(0, 0);
    });
    return () => {
      cancelAnimationFrame(frame);
      setCollectionTheme(null);
    };
  }, [collection.themeId, setCollectionTheme]);

  const handleBack = useCallback(() => {
    router.push(`/play/${collection.id}`);
  }, [collection.id, router]);

  const ModeIcon = mode.id === 'daily' ? Calendar : InfinityIcon;

  return (
    <main className={styles.page} data-view="gameplay" data-collection={collection.id}>
      <motion.section
        aria-labelledby="gameplay-heading"
        className={styles.placeholderContainer}
        initial={reduced ? false : { opacity: 0, y: 8 }}
        animate={{ opacity: 1, y: 0 }}
        transition={reduced ? { duration: 0 } : { duration: 0.2, ease: [0.2, 0, 0, 1] }}
      >
        <div className={styles.placeholderArtwork}>
          <CollectionArtwork
            artwork={collection.artwork}
            sizes={
              collection.isCombined
                ? '(max-width: 639px) 220px, 300px'
                : '(max-width: 639px) 180px, 240px'
            }
            priority
            className={collection.isCombined ? styles.masterImage : styles.deviceImage}
          />
        </div>

        <div className="flex flex-wrap items-center justify-center gap-2">
          <span className={styles.collectionName}>{collection.name}</span>
          <StatusBadge variant={mode.id === 'daily' ? 'information' : 'default'}>
            {mode.name}
          </StatusBadge>
        </div>

        <h1 id="gameplay-heading" ref={headingRef} tabIndex={-1} className={styles.title}>
          Gameplay Coming Soon
        </h1>

        <p className={styles.subtitle}>
          <ModeIcon aria-hidden className="mr-1.5 inline size-4 align-text-bottom text-highlight" />
          The {collection.name} {mode.name.toLowerCase()} guessing engine will arrive in an upcoming
          phase.
        </p>

        <GameButton
          size="lg"
          variant="outline"
          leadingIcon={<ArrowLeft aria-hidden className="size-4" />}
          onClick={handleBack}
        >
          Back to Game Modes
        </GameButton>
      </motion.section>
    </main>
  );
}
