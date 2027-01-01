import type { ThemeId } from '@/config/themes';

export type CollectionId =
  'classic' | 'alien-force' | 'ultimate-alien' | 'omniverse' | 'master-control';

export type CollectionArtwork =
  | {
      kind: 'vector';
      id: CollectionId;
    }
  | {
      kind: 'image';
      src: string;
      alt: string;
      width: number;
      height: number;
      fallbackId: CollectionId;
      sizes?: string;
    };

export type CollectionDefinition = {
  readonly id: CollectionId;
  readonly name: string;
  readonly description: string;
  readonly themeId: ThemeId;
  readonly releaseYear: number | null;
  readonly alienCount: number | null;
  readonly artwork: CollectionArtwork;
  readonly displayOrder: number;
  readonly isCombined: boolean;
  readonly isAvailable: boolean;
};
