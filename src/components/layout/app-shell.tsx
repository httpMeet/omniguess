import { HomeFlowProvider } from '@/components/layout/home-flow';
import type { ReactNode } from 'react';
import { AmbientBackground } from '@/components/background/ambient-background';
import { FloatingNavbar } from '@/components/layout/floating-navbar';

export function AppShell({ children }: { children: ReactNode }) {
  return (
    <div className="isolate flex min-h-dvh flex-col">
      <a
        href="#page-content"
        className="sr-only focus:not-sr-only focus:fixed focus:top-4 focus:left-4 focus:z-50 focus:rounded-lg focus:bg-primary focus:p-3 focus:text-primary-foreground"
      >
        Skip to content
      </a>
      <AmbientBackground />
      <HomeFlowProvider>
        <FloatingNavbar />
        <div id="page-content" tabIndex={-1} className="flex flex-1 flex-col outline-none">
          {children}
        </div>
      </HomeFlowProvider>
    </div>
  );
}
