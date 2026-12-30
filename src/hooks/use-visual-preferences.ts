'use client';

import { useSyncExternalStore } from 'react';
import { create } from 'zustand';
import { z } from 'zod';

const key = 'omniguess.visual-preferences';
const schema = z.strictObject({
  particles: z.boolean(),
  grid: z.boolean(),
  glow: z.boolean(),
  reduceMotion: z.boolean(),
});
type Preferences = z.infer<typeof schema>;
const defaults: Preferences = { particles: true, grid: true, glow: true, reduceMotion: false };

type VisualState = {
  preferences: Preferences;
  update: (name: keyof Preferences, enabled: boolean) => void;
  reset: () => void;
};

function persist(preferences: Preferences | null) {
  try {
    if (preferences) localStorage.setItem(key, JSON.stringify(preferences));
    else localStorage.removeItem(key);
  } catch {
    // Storage can be blocked. Keep the session controls functional.
  }
}

const useVisualStore = create<VisualState>((set, get) => ({
  preferences: defaults,
  update(name, enabled) {
    const preferences = { ...get().preferences, [name]: enabled };
    set({ preferences });
    persist(preferences);
  },
  reset() {
    set({ preferences: defaults });
    persist(null);
  },
}));

// Zustand preserves its original snapshot for server rendering and hydration.
const media =
  typeof window === 'undefined' ? null : window.matchMedia('(prefers-reduced-motion: reduce)');
if (typeof window !== 'undefined') {
  try {
    const result = schema.safeParse(JSON.parse(localStorage.getItem(key) ?? 'null'));
    if (result.success) useVisualStore.setState({ preferences: result.data });
  } catch {
    // Missing, denied or malformed storage keeps the defaults.
  }
}

// Effects can start before React switches from the server snapshot to browser state.
export function motionIsReduced() {
  return !!media?.matches || useVisualStore.getState().preferences.reduceMotion;
}

function subscribe(listener: () => void) {
  media?.addEventListener('change', listener);
  return () => media?.removeEventListener('change', listener);
}

export function useVisualPreferences() {
  const state = useVisualStore();
  const systemReduced = useSyncExternalStore(
    subscribe,
    () => media?.matches ?? false,
    () => false,
  );
  return { ...state, systemReduced, reduced: systemReduced || state.preferences.reduceMotion };
}
