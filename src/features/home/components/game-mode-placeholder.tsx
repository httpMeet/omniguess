'use client';

import { useCallback, useEffect, useRef } from 'react';
import { useRouter } from 'next/navigation';
import { motion } from 'motion/react';
import { ArrowLeft } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { CollectionArtwork } from '@/features/home/components/artwork/collection-artwork';
import { useTheme } from '@/hooks/use-theme';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';
import type { CollectionDefinition } from '@/features/home/types/collection';
import styles from './home.module.css';

export function GameModePlaceholder({ collection }: { collection: CollectionDefinition }) {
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
    router.push('/play');
  }, [router]);

  const metaLabel = collection.isCombined
    ? 'All Eras'
    : collection.releaseYear !== null
      ? String(collection.releaseYear)
      : null;

  return (
    <main className={styles.home} data-view="mode">
      <motion.section
        aria-labelledby="game-mode-heading"
        data-collection={collection.id}
        className={styles.modePlaceholder}
        initial={reduced ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={reduced ? { duration: 0 } : { duration: 0.24, ease: [0.2, 0, 0, 1] }}
      >
        <div className={styles.modeArtworkFrame}>
          <CollectionArtwork
            artwork={collection.artwork}
            sizes={
              collection.isCombined
                ? '(max-width: 639px) 240px, 340px'
                : '(max-width: 639px) 200px, 280px'
            }
            className={collection.isCombined ? styles.masterArtworkImage : undefined}
          />
        </div>
        <p className={styles.modeCollectionMeta}>
          <span>{collection.name}</span>
          {metaLabel && <span className={styles.metaChip}>{metaLabel}</span>}
        </p>
        <h1
          id="game-mode-heading"
          ref={headingRef}
          tabIndex={-1}
          className={styles.collectionTitle}
        >
          Choose Your Game Mode
        </h1>
        <GameButton
          size="lg"
          variant="outline"
          leadingIcon={<ArrowLeft aria-hidden className="size-4" />}
          onClick={handleBack}
        >
          Back
        </GameButton>
      </motion.section>
    </main>
  );
}
