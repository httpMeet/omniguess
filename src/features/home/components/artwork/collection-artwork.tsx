'use client';

import { useState, type ComponentType } from 'react';
import Image from 'next/image';
import type {
  CollectionArtwork as CollectionArtworkConfig,
  CollectionId,
} from '@/features/home/types/collection';
import { ClassicArtwork } from '@/features/home/components/artwork/classic-artwork';
import { AlienForceArtwork } from '@/features/home/components/artwork/alien-force-artwork';
import { UltimateAlienArtwork } from '@/features/home/components/artwork/ultimate-alien-artwork';
import { OmniverseArtwork } from '@/features/home/components/artwork/omniverse-artwork';
import { MasterControlArtwork } from '@/features/home/components/artwork/master-control-artwork';
import { cn } from '@/lib/utils';
import styles from '../home.module.css';

const vectorArtwork: Record<CollectionId, ComponentType<{ className?: string }>> = {
  classic: ClassicArtwork,
  'alien-force': AlienForceArtwork,
  'ultimate-alien': UltimateAlienArtwork,
  omniverse: OmniverseArtwork,
  'master-control': MasterControlArtwork,
};

export function CollectionArtwork({
  artwork,
  className,
  decorative = false,
  sizes,
  priority = true,
}: {
  artwork: CollectionArtworkConfig;
  className?: string;
  decorative?: boolean;
  sizes?: string;
  priority?: boolean;
}) {
  const [failedSrc, setFailedSrc] = useState<string | null>(null);

  if (artwork.kind === 'image' && failedSrc !== artwork.src) {
    return (
      <Image
        src={artwork.src}
        alt={decorative ? '' : artwork.alt}
        width={artwork.width}
        height={artwork.height}
        sizes={sizes ?? artwork.sizes}
        priority={priority}
        draggable={false}
        aria-hidden={decorative || undefined}
        onError={() => setFailedSrc(artwork.src)}
        className={cn(styles.artworkImage, className)}
      />
    );
  }

  const fallbackId = artwork.kind === 'image' ? artwork.fallbackId : artwork.id;
  const Vector = vectorArtwork[fallbackId];
  return <Vector className={className} />;
}
