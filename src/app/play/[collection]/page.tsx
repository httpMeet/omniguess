import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { collections, getCollectionById, isCollectionId } from '@/features/home/config/collections';
import { GameModePlaceholder } from '@/features/home/components/game-mode-placeholder';

export const instant = false;

export function generateStaticParams() {
  return collections.map(({ id }) => ({ collection: id }));
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ collection: string }>;
}): Promise<Metadata> {
  const { collection: slug } = await params;
  if (!isCollectionId(slug)) {
    return { title: 'Collection Not Found — OmniGuess' };
  }
  const collection = getCollectionById(slug);
  return {
    title: `${collection.name} — OmniGuess`,
    description: collection.description,
  };
}

export default async function CollectionModePage({
  params,
}: {
  params: Promise<{ collection: string }>;
}) {
  const { collection: slug } = await params;
  if (!isCollectionId(slug)) {
    notFound();
  }
  const collection = getCollectionById(slug);
  return <GameModePlaceholder collection={collection} />;
}
