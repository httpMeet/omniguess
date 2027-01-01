'use client';

import { createContext, useContext, useState, type ReactNode } from 'react';
import { motionIsReduced } from '@/hooks/use-visual-preferences';

type Screen = 'home' | 'activating' | 'collection';
const HomeFlow = createContext<{
  screen: Screen;
  play: () => void;
  home: () => void;
  finish: () => void;
} | null>(null);

// The persistent navbar and hero share only this short-lived screen state.
export function HomeFlowProvider({ children }: { children: ReactNode }) {
  const [screen, setScreen] = useState<Screen>('home');
  function play() {
    const next = motionIsReduced() ? 'collection' : 'activating';
    setScreen((current) => (current === 'home' ? next : current));
  }
  function finish() {
    setScreen((current) => (current === 'activating' ? 'collection' : current));
  }
  return (
    <HomeFlow.Provider value={{ screen, play, finish, home: () => setScreen('home') }}>
      {children}
    </HomeFlow.Provider>
  );
}

export function useHomeFlow() {
  const flow = useContext(HomeFlow);
  if (!flow) throw new Error('useHomeFlow requires HomeFlowProvider');
  return flow;
}
