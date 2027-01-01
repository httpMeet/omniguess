import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { collections, getCollectionById, isCollectionId } from '@/features/home/config/collections';
import { gameModes, getGameModeById, isGameModeId } from '@/features/game/config/game-rules';
import { GameplayPlaceholder } from '@/features/game/components/gameplay-placeholder';

export const instant = false;

export function generateStaticParams() {
  return collections.flatMap((collection) =>
    gameModes.map((mode) => ({
      collection: collection.id,
      mode: mode.id,
    })),
  );
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ collection: string; mode: string }>;
}): Promise<Metadata> {
  const { collection: collectionSlug, mode: modeSlug } = await params;
  if (!isCollectionId(collectionSlug) || !isGameModeId(modeSlug)) {
    return { title: 'Game Not Found — OmniGuess' };
  }
  const collection = getCollectionById(collectionSlug);
  const mode = getGameModeById(modeSlug);
  return {
    title: `${collection.name} ${mode.name} — OmniGuess`,
    description: `${mode.name} for the ${collection.name} collection.`,
  };
}

export default async function GameplayPlaceholderPage({
  params,
}: {
  params: Promise<{ collection: string; mode: string }>;
}) {
  const { collection: collectionSlug, mode: modeSlug } = await params;
  if (!isCollectionId(collectionSlug) || !isGameModeId(modeSlug)) {
    notFound();
  }
  const collection = getCollectionById(collectionSlug);
  const mode = getGameModeById(modeSlug);
  return <GameplayPlaceholder collection={collection} mode={mode} />;
}
