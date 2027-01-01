'use client';

import { useEffect, type RefObject } from 'react';
import { motion } from 'motion/react';
import { ArrowLeft } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { CollectionCard } from '@/features/home/components/collection-card';
import { combinedCollections, primaryCollections } from '@/features/home/config/collections';
import type { CollectionDefinition, CollectionId } from '@/features/home/types/collection';
import styles from './home.module.css';

type CollectionScreenProps = {
  headingRef: RefObject<HTMLHeadingElement | null>;
  cardRefs: RefObject<Partial<Record<CollectionId, HTMLButtonElement | null>>>;
  restoreFocusId: CollectionId | null;
  onFocusRestored: () => void;
  activatingCollectionId: CollectionId | null;
  reduced: boolean;
  onSelect: (collection: CollectionDefinition) => void;
  onBack: () => void;
};

export function CollectionScreen({
  headingRef,
  cardRefs,
  restoreFocusId,
  onFocusRestored,
  activatingCollectionId,
  reduced,
  onSelect,
  onBack,
}: CollectionScreenProps) {
  const isTransitioning = activatingCollectionId !== null;

  useEffect(() => {
    const frame = requestAnimationFrame(() => {
      if (restoreFocusId) {
        const card = cardRefs.current[restoreFocusId];
        if (card) {
          card.focus({ preventScroll: true });
          onFocusRestored();
          return;
        }
      }
      headingRef.current?.focus({ preventScroll: true });
      window.scrollTo(0, 0);
      onFocusRestored();
    });
    return () => cancelAnimationFrame(frame);
    // Run only when CollectionScreen mounts after exit transition finishes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return (
    <motion.section
      aria-labelledby="collection-heading"
      className={styles.collectionScreen}
      initial={reduced ? false : { opacity: 0, y: 10 }}
      animate={{ opacity: 1, y: 0 }}
      exit={reduced ? undefined : { opacity: 0, y: -8 }}
      transition={reduced ? { duration: 0 } : { duration: 0.28, ease: [0.2, 0, 0, 1] }}
    >
      <div className={styles.collectionHeader}>
        <div className={styles.backRow}>
          <GameButton
            variant="ghost"
            size="sm"
            leadingIcon={<ArrowLeft aria-hidden className="size-4" />}
            disabled={isTransitioning}
            onClick={onBack}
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
                  : { duration: 0.3, delay: 0.05 + index * 0.045, ease: [0.2, 0, 0, 1] }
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
                onSelect={onSelect}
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
            initial={reduced ? false : { opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={
              reduced ? { duration: 0 } : { duration: 0.34, delay: 0.24, ease: [0.2, 0, 0, 1] }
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
              onSelect={onSelect}
            />
          </motion.div>
        );
      })}
    </motion.section>
  );
}
