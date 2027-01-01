import { notFound } from 'next/navigation';
import ThemePreview from './theme-preview';

export default function ThemesPage() {
  if (process.env.NODE_ENV !== 'development') notFound();
  return <ThemePreview />;
}
