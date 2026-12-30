import { notFound } from 'next/navigation';

export default async function ThemesPage() {
  if (process.env.NODE_ENV === 'development') {
    const { default: ThemePreview } = await import('./theme-preview');
    return <ThemePreview />;
  }
  notFound();
}
