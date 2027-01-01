'use client';

import type { Ref } from 'react';
import { ArrowRight, CheckCircle2 } from 'lucide-react';
import { SelectionCard } from '@/components/shared/selection-card';
import { CollectionArtwork } from '@/features/home/components/artwork/collection-artwork';
import type { CollectionDefinition } from '@/features/home/types/collection';
import { cn } from '@/lib/utils';
import styles from './home.module.css';

type CollectionCardProps = {
  collection: CollectionDefinition;
  selected?: boolean;
  activating?: boolean;
  disabled?: boolean;
  variant?: 'primary' | 'featured';
  buttonRef?: Ref<HTMLButtonElement>;
  onSelect: (collection: CollectionDefinition) => void;
};

export function CollectionCard({
  collection,
  selected = false,
  activating = false,
  disabled = false,
  variant = 'primary',
  buttonRef,
  onSelect,
}: CollectionCardProps) {
  const isFeatured = variant === 'featured';
  const metaLabel = collection.isCombined
    ? 'All Eras'
    : collection.releaseYear !== null
      ? String(collection.releaseYear)
      : null;

  const accessibleParts = [
    collection.name,
    metaLabel,
    collection.alienCount !== null ? `${collection.alienCount} aliens` : null,
    collection.description,
  ].filter(Boolean);

  return (
    <SelectionCard
      ref={buttonRef}
      title={collection.name}
      description={collection.description}
      selected={selected}
      disabled={disabled || !collection.isAvailable}
      data-collection={collection.id}
      data-featured={isFeatured || undefined}
      data-activating={activating || undefined}
      aria-label={accessibleParts.join(' — ')}
      onClick={() => onSelect(collection)}
      className={cn(styles.collectionCard, isFeatured && styles.masterControlCard)}
      contentClassName={cn(styles.collectionContent, isFeatured && styles.masterControlContent)}
      image={
        <span className={cn(styles.artworkFrame, isFeatured && styles.masterArtworkFrame)}>
          <CollectionArtwork
            artwork={collection.artwork}
            decorative
            className={isFeatured ? styles.masterArtworkImage : undefined}
          />
        </span>
      }
      badge={
        isFeatured && metaLabel ? (
          <span className={styles.allErasBadge}>{metaLabel}</span>
        ) : undefined
      }
      meta={
        <span className={styles.collectionMeta}>
          {!isFeatured && metaLabel && <span className={styles.metaChip}>{metaLabel}</span>}
          {collection.alienCount !== null && (
            <span className={styles.metaChip}>{collection.alienCount} Aliens</span>
          )}
        </span>
      }
      indicator={
        <span className={styles.selectionIndicator} aria-hidden="true">
          <span className={styles.indicatorLabel}>
            {selected ? 'Selected' : isFeatured ? 'Enter Challenge' : 'Select'}
          </span>
          {selected ? (
            <CheckCircle2 className={styles.indicatorIcon} />
          ) : (
            <ArrowRight className={styles.indicatorIcon} />
          )}
        </span>
      }
    />
  );
}
