import { notFound } from 'next/navigation';
import ShellPreview from './shell-preview';

export default function ShellPage() {
  if (process.env.NODE_ENV !== 'development') notFound();
  return <ShellPreview />;
}
