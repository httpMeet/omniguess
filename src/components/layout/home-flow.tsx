'use client';

import { createContext, useCallback, useContext, useRef, useState, type ReactNode } from 'react';
import { motionIsReduced } from '@/hooks/use-visual-preferences';

export type HomeScreenState = 'home' | 'activating' | 'collection' | 'mode';
export type NavigableScreen = 'home' | 'collection' | 'mode';

type HomeFlowValue = {
  screen: HomeScreenState;
  selectedCollectionId: string | null;
  play: () => void;
  home: () => void;
  finish: () => void;
  openCollections: () => void;
  openMode: (collectionId: string) => void;
  syncFromHistory: (screen: NavigableScreen, collectionId: string | null) => void;
  onCancelPending: (handler: () => void) => () => void;
};

const HomeFlow = createContext<HomeFlowValue | null>(null);

// The persistent navbar and homepage flow share only this short-lived screen state.
export function HomeFlowProvider({ children }: { children: ReactNode }) {
  const [screen, setScreen] = useState<HomeScreenState>('home');
  const [selectedCollectionId, setSelectedCollectionId] = useState<string | null>(null);
  const cancelHandlers = useRef(new Set<() => void>());

  const cancelPending = useCallback(() => {
    cancelHandlers.current.forEach((handler) => handler());
  }, []);

  const onCancelPending = useCallback((handler: () => void) => {
    cancelHandlers.current.add(handler);
    return () => {
      cancelHandlers.current.delete(handler);
    };
  }, []);

  const play = useCallback(() => {
    cancelPending();
    setScreen((current) => {
      if (current === 'home') {
        return motionIsReduced() ? 'collection' : 'activating';
      }
      if (current === 'mode') {
        return 'collection';
      }
      return current;
    });
  }, [cancelPending]);

  const finish = useCallback(() => {
    setScreen((current) => (current === 'activating' ? 'collection' : current));
  }, []);

  const home = useCallback(() => {
    cancelPending();
    setSelectedCollectionId(null);
    setScreen('home');
  }, [cancelPending]);

  const openCollections = useCallback(() => {
    cancelPending();
    setScreen('collection');
  }, [cancelPending]);

  const openMode = useCallback((collectionId: string) => {
    setSelectedCollectionId(collectionId);
    setScreen('mode');
  }, []);

  const syncFromHistory = useCallback(
    (nextScreen: NavigableScreen, collectionId: string | null) => {
      cancelPending();
      setSelectedCollectionId(nextScreen === 'mode' ? collectionId : null);
      setScreen(nextScreen);
    },
    [cancelPending],
  );

  return (
    <HomeFlow.Provider
      value={{
        screen,
        selectedCollectionId,
        play,
        home,
        finish,
        openCollections,
        openMode,
        syncFromHistory,
        onCancelPending,
      }}
    >
      {children}
    </HomeFlow.Provider>
  );
}

export function useHomeFlow() {
  const flow = useContext(HomeFlow);
  if (!flow) throw new Error('useHomeFlow requires HomeFlowProvider');
  return flow;
}
