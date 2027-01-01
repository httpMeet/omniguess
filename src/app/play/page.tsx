import type { Metadata } from 'next';
import { CollectionScreen } from '@/features/home/components/collection-screen';

export const metadata: Metadata = {
  title: 'Choose Your Collection — OmniGuess',
  description: 'Select an era and put your alien knowledge to the test.',
};

export default function PlayPage() {
  return <CollectionScreen />;
}
