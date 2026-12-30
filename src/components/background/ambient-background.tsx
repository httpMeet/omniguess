'use client';

import { useLayoutEffect } from 'react';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';
import { ParticleField } from '@/components/background/particle-field';

export function AmbientBackground() {
  const { preferences, reduced } = useVisualPreferences();
  useLayoutEffect(() => {
    const root = document.documentElement;
    root.toggleAttribute('data-reduce-motion', reduced);
    return () => root.removeAttribute('data-reduce-motion');
  }, [reduced]);
  return (
    <div
      aria-hidden="true"
      className="pointer-events-none fixed inset-0 -z-10 overflow-hidden bg-background"
    >
      {preferences.glow && <div className="ambient-light absolute inset-0" />}
      {preferences.grid && <div className="ambient-grid absolute inset-0" />}
      {preferences.particles && !reduced && <ParticleField />}
    </div>
  );
}
