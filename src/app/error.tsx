'use client';

import { Button } from '@/components/ui/button';

export default function ErrorPage({ retry }: { retry: () => void }) {
  return (
    <main className="flex min-h-dvh flex-col items-center justify-center gap-6 p-6 text-center">
      <h1 role="alert" className="text-2xl font-semibold">
        We couldn’t load this page.
      </h1>
      <Button onClick={() => retry()}>Try again</Button>
    </main>
  );
}
