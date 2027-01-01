'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { motion } from 'motion/react';
import { ArrowLeft } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { CollectionCard } from '@/features/home/components/collection-card';
import { combinedCollections, primaryCollections } from '@/features/home/config/collections';
import { useTheme } from '@/hooks/use-theme';
import { motionIsReduced, useVisualPreferences } from '@/hooks/use-visual-preferences';
import type { CollectionDefinition, CollectionId } from '@/features/home/types/collection';
import styles from './home.module.css';

const COLLECTION_ACTIVATION_MS = 340;

// Ephemeral in-memory focus return target (never persisted across reloads).
let lastSelectedCollectionId: CollectionId | null = null;

export function CollectionScreen() {
  const router = useRouter();
  const { setCollectionTheme } = useTheme();
  const { reduced } = useVisualPreferences();

  const [activatingCollectionId, setActivatingCollectionId] = useState<CollectionId | null>(null);
  const headingRef = useRef<HTMLHeadingElement>(null);
  const cardRefs = useRef<Partial<Record<CollectionId, HTMLButtonElement | null>>>({});
  const timerRef = useRef<number | null>(null);
  const isTransitioning = activatingCollectionId !== null;

  useEffect(() => {
    setCollectionTheme(null);
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    };
  }, [setCollectionTheme]);

  useEffect(() => {
    const returnId = lastSelectedCollectionId;
    lastSelectedCollectionId = null;
    const frame = requestAnimationFrame(() => {
      if (returnId) {
        const card = cardRefs.current[returnId];
        if (card) {
          card.focus({ preventScroll: true });
          return;
        }
      }
      headingRef.current?.focus({ preventScroll: true });
      window.scrollTo(0, 0);
    });
    return () => cancelAnimationFrame(frame);
  }, []);

  const handleSelect = useCallback(
    (collection: CollectionDefinition) => {
      if (!collection.isAvailable || activatingCollectionId !== null) return;
      lastSelectedCollectionId = collection.id;
      setCollectionTheme(collection.themeId);

      const targetHref = `/play/${collection.id}`;
      router.prefetch(targetHref);

      if (reduced || motionIsReduced()) {
        router.push(targetHref);
        return;
      }

      setActivatingCollectionId(collection.id);
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        router.push(targetHref);
        setActivatingCollectionId(null);
      }, COLLECTION_ACTIVATION_MS);
    },
    [activatingCollectionId, reduced, router, setCollectionTheme],
  );

  const handleBack = useCallback(() => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    setActivatingCollectionId(null);
    setCollectionTheme(null);
    lastSelectedCollectionId = null;
    router.push('/');
  }, [router, setCollectionTheme]);

  return (
    <main className={styles.home} data-view="collection">
      <motion.section
        aria-labelledby="collection-heading"
        className={styles.collectionScreen}
        initial={reduced ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={reduced ? { duration: 0 } : { duration: 0.24, ease: [0.2, 0, 0, 1] }}
      >
        <div className={styles.collectionHeader}>
          <div className={styles.backRow}>
            <GameButton
              variant="ghost"
              size="sm"
              leadingIcon={<ArrowLeft aria-hidden className="size-4" />}
              disabled={isTransitioning}
              onClick={handleBack}
              className={styles.backButton}
            >
              Back
            </GameButton>
          </div>
          <h1
            id="collection-heading"
            ref={headingRef}
            tabIndex={-1}
            className={styles.collectionTitle}
          >
            Choose Your Collection
          </h1>
          <p className={styles.collectionSubtitle}>
            Select an era and put your alien knowledge to the test.
          </p>
        </div>

        <div className={styles.collectionGrid} role="list" aria-label="Era collections">
          {primaryCollections.map((collection, index) => {
            const isSelected = activatingCollectionId === collection.id;
            return (
              <motion.div
                key={collection.id}
                role="listitem"
                className={styles.collectionGridItem}
                initial={reduced ? false : { opacity: 0, y: 14 }}
                animate={{ opacity: 1, y: 0 }}
                transition={
                  reduced
                    ? { duration: 0 }
                    : { duration: 0.26, delay: 0.04 + index * 0.04, ease: [0.2, 0, 0, 1] }
                }
              >
                <CollectionCard
                  collection={collection}
                  selected={isSelected}
                  activating={isSelected}
                  disabled={isTransitioning && !isSelected}
                  buttonRef={(node) => {
                    cardRefs.current[collection.id] = node;
                  }}
                  onSelect={handleSelect}
                />
              </motion.div>
            );
          })}
        </div>

        {combinedCollections.map((collection) => {
          const isSelected = activatingCollectionId === collection.id;
          return (
            <motion.div
              key={collection.id}
              className={styles.masterControlWrapper}
              initial={reduced ? false : { opacity: 0, y: 14 }}
              animate={{ opacity: 1, y: 0 }}
              transition={
                reduced ? { duration: 0 } : { duration: 0.28, delay: 0.2, ease: [0.2, 0, 0, 1] }
              }
            >
              <CollectionCard
                collection={collection}
                variant="featured"
                selected={isSelected}
                activating={isSelected}
                disabled={isTransitioning && !isSelected}
                buttonRef={(node) => {
                  cardRefs.current[collection.id] = node;
                }}
                onSelect={handleSelect}
              />
            </motion.div>
          );
        })}
      </motion.section>
    </main>
  );
}
