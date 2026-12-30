import Link from 'next/link';
import { buttonVariants } from '@/components/ui/button';

export default function NotFound() {
  return (
    <main className="flex min-h-dvh flex-col items-center justify-center gap-6 p-6 text-center">
      <p className="font-mono text-primary">404</p>
      <h1 className="text-2xl font-semibold">Page not found</h1>
      <Link href="/" className={buttonVariants()}>
        Return home
      </Link>
    </main>
  );
}
