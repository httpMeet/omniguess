import type { CollectionDefinition, CollectionId } from '@/features/home/types/collection';

export const collections: readonly CollectionDefinition[] = [
  {
    id: 'classic',
    name: 'Classic',
    description: 'Go back to where the adventure began.',
    themeId: 'classic',
    releaseYear: 2005,
    alienCount: null,
    artwork: {
      kind: 'image',
      src: '/images/collections/classic.webp',
      alt: 'Classic series device artwork',
      width: 360,
      height: 293,
      fallbackId: 'classic',
      sizes: '(max-width: 639px) 104px, (max-width: 1023px) 240px, 220px',
    },
    displayOrder: 1,
    isCombined: false,
    isAvailable: true,
  },
  {
    id: 'alien-force',
    name: 'Alien Force',
    description: 'Discover a new generation of alien abilities.',
    themeId: 'alien-force',
    releaseYear: 2008,
    alienCount: null,
    artwork: {
      kind: 'image',
      src: '/images/collections/alien-force.webp',
      alt: 'Alien Force series device artwork',
      width: 266,
      height: 366,
      fallbackId: 'alien-force',
      sizes: '(max-width: 639px) 96px, (max-width: 1023px) 200px, 180px',
    },
    displayOrder: 2,
    isCombined: false,
    isAvailable: true,
  },
  {
    id: 'ultimate-alien',
    name: 'Ultimate Alien',
    description: 'Explore the power of evolved transformations.',
    themeId: 'ultimate-alien',
    releaseYear: 2010,
    alienCount: null,
    artwork: {
      kind: 'image',
      src: '/images/collections/ultimate-alien.webp',
      alt: 'Ultimate Alien series device artwork',
      width: 784,
      height: 617,
      fallbackId: 'ultimate-alien',
      sizes: '(max-width: 639px) 104px, (max-width: 1023px) 240px, 220px',
    },
    displayOrder: 3,
    isCombined: false,
    isAvailable: true,
  },
  {
    id: 'omniverse',
    name: 'Omniverse',
    description: 'Explore a universe of extraordinary possibilities.',
    themeId: 'omniverse',
    releaseYear: 2012,
    alienCount: null,
    artwork: {
      kind: 'image',
      src: '/images/collections/omniverse.webp',
      alt: 'Omniverse series device artwork',
      width: 360,
      height: 344,
      fallbackId: 'omniverse',
      sizes: '(max-width: 639px) 100px, (max-width: 1023px) 220px, 200px',
    },
    displayOrder: 4,
    isCombined: false,
    isAvailable: true,
  },
  {
    id: 'master-control',
    name: 'Master Control',
    description: 'All four collections. One ultimate challenge.',
    themeId: 'master-control',
    releaseYear: null,
    alienCount: null,
    artwork: {
      kind: 'image',
      src: '/images/collections/master-control.webp',
      alt: 'Master Control holographic device artwork',
      width: 1280,
      height: 1280,
      fallbackId: 'master-control',
      sizes: '(max-width: 639px) 110px, (max-width: 1023px) 220px, 260px',
    },
    displayOrder: 5,
    isCombined: true,
    isAvailable: true,
  },
] as const;

const collectionIds = collections.map((collection) => collection.id);

export function isCollectionId(value: unknown): value is CollectionId {
  return collectionIds.some((id) => value === id);
}

export function getCollectionById(id: CollectionId): CollectionDefinition {
  const match = collections.find((collection) => collection.id === id);
  if (!match) {
    throw new Error(`Unknown collection: ${id}`);
  }
  return match;
}

export const primaryCollections = collections
  .filter((collection) => !collection.isCombined)
  .sort((a, b) => a.displayOrder - b.displayOrder);

export const combinedCollections = collections
  .filter((collection) => collection.isCombined)
  .sort((a, b) => a.displayOrder - b.displayOrder);
