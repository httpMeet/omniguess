import { notFound } from 'next/navigation';

export default async function ComponentsPage() {
  if (process.env.NODE_ENV === 'development') {
    const { default: Showcase } = await import('./component-showcase');
    return <Showcase />;
  }
  notFound();
}
