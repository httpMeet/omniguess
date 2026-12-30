'use client';

import { useContext } from 'react';
import { useStore } from 'zustand';
import { ThemeContext, resolveTheme } from '@/components/providers/theme-provider';
import { themes, type ThemeMode } from '@/config/themes';

export function useTheme() {
  const store = useContext(ThemeContext);
  if (!store) throw new Error('useTheme requires ThemeProvider');
  const state = useStore(store);
  const themeMode: ThemeMode = state.preferredTheme === null ? 'auto' : 'manual';
  return { ...state, activeTheme: resolveTheme(state), themeMode, availableThemes: themes };
}
