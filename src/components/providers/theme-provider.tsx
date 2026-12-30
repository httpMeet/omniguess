'use client';

import { createContext, useState, type ReactNode } from 'react';
import { createStore } from 'zustand/vanilla';
import { isThemeId, themes, themeKey, type ThemeId, type ThemeMode } from '@/config/themes';

type ThemeState = {
  preferredTheme: ThemeId | null;
  collectionTheme: ThemeId | null;
  setTheme: (id: ThemeId) => void;
  setThemeMode: (mode: ThemeMode) => void;
  setCollectionTheme: (id: ThemeId | null) => void;
  resetTheme: () => void;
};

export function resolveTheme({ preferredTheme, collectionTheme }: ThemeState) {
  return preferredTheme ?? collectionTheme ?? themes[0].id;
}

function savePreference(id: ThemeId | null) {
  try {
    if (id === null) localStorage.removeItem(themeKey);
    else localStorage.setItem(themeKey, JSON.stringify(id));
  } catch {
    // The in-memory preference remains usable in restricted browsers.
  }
}

function createThemeStore() {
  const store = createStore<ThemeState>((set, get) => ({
    preferredTheme: null,
    collectionTheme: null,
    setTheme: (id) => {
      if (!isThemeId(id)) return;
      set({ preferredTheme: id });
      savePreference(id);
    },
    setThemeMode: (mode) => {
      const preferredTheme = mode === 'manual' ? resolveTheme(get()) : null;
      set({ preferredTheme });
      savePreference(preferredTheme);
    },
    setCollectionTheme: (id) => set({ collectionTheme: isThemeId(id) ? id : null }),
    resetTheme: () => {
      set({ preferredTheme: null, collectionTheme: null });
      savePreference(null);
    },
  }));

  // Zustand retains the initial automatic snapshot for SSR and React hydration.
  if (typeof window !== 'undefined') {
    try {
      const saved: unknown = JSON.parse(localStorage.getItem(themeKey) ?? 'null');
      if (isThemeId(saved)) store.setState({ preferredTheme: saved });
    } catch {
      // Malformed JSON and denied storage both use automatic mode.
    }
    store.subscribe((state) => {
      document.documentElement.dataset.theme = resolveTheme(state);
    });
  }
  return store;
}

export const ThemeContext = createContext<ReturnType<typeof createThemeStore> | null>(null);

export function ThemeProvider({ children }: { children: ReactNode }) {
  const [store] = useState(createThemeStore);
  return <ThemeContext.Provider value={store}>{children}</ThemeContext.Provider>;
}
