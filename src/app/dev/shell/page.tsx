import { notFound } from 'next/navigation';

export default async function ShellPage() {
  if (process.env.NODE_ENV === 'development') {
    const { default: ShellPreview } = await import('./shell-preview');
    return <ShellPreview />;
  }
  notFound();
}
