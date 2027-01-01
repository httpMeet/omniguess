'use client';

import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { ArrowRight } from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { motionDuration } from '@/config/animations';
import { useHomeFlow, type NavigableScreen } from '@/components/layout/home-flow';
import { useTheme } from '@/hooks/use-theme';
import { motionIsReduced, useVisualPreferences } from '@/hooks/use-visual-preferences';
import { InteractiveDial } from '@/features/home/components/interactive-dial';
import { CollectionScreen } from '@/features/home/components/collection-screen';
import { GameModePlaceholder } from '@/features/home/components/game-mode-placeholder';
import { getCollectionById, isCollectionId } from '@/features/home/config/collections';
import type { CollectionDefinition, CollectionId } from '@/features/home/types/collection';
import styles from './home.module.css';

type FlowHistoryState = {
  omniScreen: NavigableScreen;
  omniCollection?: CollectionId;
};

function parseHistoryState(raw: unknown): FlowHistoryState | null {
  if (typeof raw !== 'object' || raw === null) return null;
  const candidate = raw as Record<string, unknown>;
  const omniScreen = candidate.omniScreen;
  if (omniScreen !== 'home' && omniScreen !== 'collection' && omniScreen !== 'mode') {
    return null;
  }
  if (omniScreen === 'mode') {
    if (!isCollectionId(candidate.omniCollection)) {
      return { omniScreen: 'collection' };
    }
    return { omniScreen: 'mode', omniCollection: candidate.omniCollection };
  }
  return { omniScreen };
}

function mergeHistoryState(next: FlowHistoryState) {
  const existing =
    typeof window.history.state === 'object' && window.history.state !== null
      ? (window.history.state as Record<string, unknown>)
      : {};
  return { ...existing, ...next };
}

function sameHistoryState(a: FlowHistoryState | null, b: FlowHistoryState) {
  if (!a) return false;
  return a.omniScreen === b.omniScreen && a.omniCollection === b.omniCollection;
}

const COLLECTION_ACTIVATION_MS = 380;

export function HomeScreen({ dial }: { dial: ReactNode }) {
  const {
    screen,
    selectedCollectionId,
    play,
    home,
    finish,
    openCollections,
    openMode,
    syncFromHistory,
    onCancelPending,
  } = useHomeFlow();
  const { setCollectionTheme } = useTheme();
  const { reduced } = useVisualPreferences();

  const [activatingCollectionId, setActivatingCollectionId] = useState<CollectionId | null>(null);
  const [restoreFocusId, setRestoreFocusId] = useState<CollectionId | null>(null);
  const effectiveActivatingId = screen === 'collection' ? activatingCollectionId : null;

  const headingRef = useRef<HTMLHeadingElement>(null);
  const cardRefs = useRef<Partial<Record<CollectionId, HTMLButtonElement | null>>>({});
  const lastCollectionRef = useRef<CollectionId | null>(null);
  const previousScreenRef = useRef(screen);
  const fromPopStateRef = useRef(false);
  const initializedHistoryRef = useRef(false);
  const activationTimerRef = useRef<number | null>(null);

  const activating = screen === 'activating';
  const activeCollection =
    screen === 'mode' && selectedCollectionId && isCollectionId(selectedCollectionId)
      ? getCollectionById(selectedCollectionId)
      : null;

  const clearActivationTimer = useCallback(() => {
    if (activationTimerRef.current !== null) {
      window.clearTimeout(activationTimerRef.current);
      activationTimerRef.current = null;
    }
  }, []);

  useEffect(() => clearActivationTimer, [clearActivationTimer]);

  // Synchronize contextual collection theme whenever the active screen changes.
  useEffect(() => {
    if (screen === 'mode' && activeCollection) {
      setCollectionTheme(activeCollection.themeId);
    } else if (screen === 'home' || screen === 'collection') {
      if (effectiveActivatingId === null) {
        setCollectionTheme(null);
      }
    }
  }, [screen, activeCollection, effectiveActivatingId, setCollectionTheme]);

  // Clear temporary collection context if HomeScreen unmounts (e.g. navigating to another route).
  useEffect(() => {
    return () => {
      setCollectionTheme(null);
    };
  }, [setCollectionTheme]);

  // Handle homepage dial -> collection activation timing.
  useEffect(() => {
    if (!activating) return;
    const timer = window.setTimeout(
      finish,
      reduced || motionIsReduced() ? 0 : motionDuration('slow') * 1000,
    );
    return () => window.clearTimeout(timer);
  }, [activating, finish, reduced]);

  // Cancel any pending collection activation timer if user leaves collection screen via navbar.
  useEffect(() => {
    if (screen !== 'collection') {
      clearActivationTimer();
    }
  }, [screen, clearActivationTimer]);

  // Cancel pending collection activation whenever navbar Play / Home / Back triggers.
  useEffect(() => {
    return onCancelPending(() => {
      clearActivationTimer();
      setActivatingCollectionId(null);
      setCollectionTheme(null);
    });
  }, [onCancelPending, clearActivationTimer, setCollectionTheme]);

  // Validate and restore history state on initial mount; subscribe to browser Back/Forward.
  useEffect(() => {
    if (!initializedHistoryRef.current) {
      initializedHistoryRef.current = true;
      const existing = parseHistoryState(window.history.state);
      if (existing && existing.omniScreen !== 'home') {
        fromPopStateRef.current = true;
        if (existing.omniScreen === 'mode' && existing.omniCollection) {
          lastCollectionRef.current = existing.omniCollection;
          setCollectionTheme(getCollectionById(existing.omniCollection).themeId);
          syncFromHistory('mode', existing.omniCollection);
        } else {
          setCollectionTheme(null);
          syncFromHistory('collection', null);
        }
      } else {
        window.history.replaceState(
          mergeHistoryState({ omniScreen: 'home' }),
          '',
          window.location.href,
        );
      }
    }

    function handlePopState(event: PopStateEvent) {
      clearActivationTimer();
      setActivatingCollectionId(null);
      const parsed = parseHistoryState(event.state) ?? { omniScreen: 'home' };
      fromPopStateRef.current = true;
      if (parsed.omniScreen === 'mode' && parsed.omniCollection) {
        lastCollectionRef.current = parsed.omniCollection;
        setCollectionTheme(getCollectionById(parsed.omniCollection).themeId);
        syncFromHistory('mode', parsed.omniCollection);
      } else {
        setCollectionTheme(null);
        syncFromHistory(parsed.omniScreen, null);
      }
    }

    window.addEventListener('popstate', handlePopState);
    return () => window.removeEventListener('popstate', handlePopState);
  }, [clearActivationTimer, setCollectionTheme, syncFromHistory]);

  // Push non-duplicate history entries when navigating via UI controls.
  useEffect(() => {
    if (!initializedHistoryRef.current || activating) return;
    const target: FlowHistoryState =
      screen === 'mode' && activeCollection
        ? { omniScreen: 'mode', omniCollection: activeCollection.id }
        : { omniScreen: screen === 'mode' ? 'collection' : screen };

    if (fromPopStateRef.current) {
      fromPopStateRef.current = false;
      return;
    }

    const current = parseHistoryState(window.history.state);
    if (!sameHistoryState(current, target)) {
      window.history.pushState(mergeHistoryState(target), '', window.location.href);
    }
  }, [screen, activeCollection, activating]);

  // Restore focus sensibly across screen transitions (CollectionScreen handles its own mount focus).
  useEffect(() => {
    const prev = previousScreenRef.current;
    previousScreenRef.current = screen;

    if (prev === screen || activating || screen === 'collection') return;

    const frame = requestAnimationFrame(() => {
      headingRef.current?.focus({ preventScroll: true });
      window.scrollTo(0, 0);
    });

    return () => cancelAnimationFrame(frame);
  }, [screen, activating]);

  const handleSelectCollection = useCallback(
    (collection: CollectionDefinition) => {
      if (!collection.isAvailable || effectiveActivatingId !== null) return;

      lastCollectionRef.current = collection.id;
      setActivatingCollectionId(collection.id);
      setCollectionTheme(collection.themeId);

      const skipDelay = reduced || motionIsReduced();
      if (skipDelay) {
        setActivatingCollectionId(null);
        openMode(collection.id);
        return;
      }

      clearActivationTimer();
      activationTimerRef.current = window.setTimeout(() => {
        activationTimerRef.current = null;
        setActivatingCollectionId(null);
        openMode(collection.id);
      }, COLLECTION_ACTIVATION_MS);
    },
    [effectiveActivatingId, clearActivationTimer, openMode, reduced, setCollectionTheme],
  );

  const handleBackToHome = useCallback(() => {
    clearActivationTimer();
    setActivatingCollectionId(null);
    setCollectionTheme(null);
    home();
  }, [clearActivationTimer, home, setCollectionTheme]);

  const handleBackToCollections = useCallback(() => {
    clearActivationTimer();
    setActivatingCollectionId(null);
    setRestoreFocusId(lastCollectionRef.current);
    setCollectionTheme(null);
    openCollections();
  }, [clearActivationTimer, openCollections, setCollectionTheme]);

  const handleFocusRestored = useCallback(() => {
    setRestoreFocusId(null);
  }, []);

  const viewKey =
    screen === 'mode' && activeCollection
      ? 'mode'
      : screen === 'collection'
        ? 'collection'
        : 'home';

  return (
    <main className={styles.home} data-view={viewKey}>
      <AnimatePresence mode="wait" initial={false}>
        {viewKey === 'collection' ? (
          <CollectionScreen
            key="collection"
            headingRef={headingRef}
            cardRefs={cardRefs}
            restoreFocusId={restoreFocusId}
            onFocusRestored={handleFocusRestored}
            activatingCollectionId={effectiveActivatingId}
            reduced={reduced}
            onSelect={handleSelectCollection}
            onBack={handleBackToHome}
          />
        ) : viewKey === 'mode' && activeCollection ? (
          <GameModePlaceholder
            key="mode"
            collection={activeCollection}
            headingRef={headingRef}
            reduced={reduced}
            onBack={handleBackToCollections}
          />
        ) : (
          <motion.section
            key="home"
            aria-label="OmniGuess home"
            className={styles.hero}
            initial={reduced ? false : { opacity: 0, y: 8 }}
            animate={
              activating && !reduced
                ? { opacity: 0, scale: 0.96, y: -6 }
                : { opacity: 1, scale: 1, y: 0 }
            }
            exit={reduced ? undefined : { opacity: 0, scale: 0.97, y: -4 }}
            transition={
              reduced
                ? { duration: 0 }
                : activating
                  ? { duration: 0.34, delay: 0.08, ease: [0.4, 0, 1, 1] }
                  : { duration: 0.28, ease: [0.2, 0, 0, 1] }
            }
          >
            <h1 ref={headingRef} tabIndex={-1} className={styles.title}>
              It&apos;s <span>Guessing</span> Time!
            </h1>
            <p className={styles.description}>
              Choose your era. Decode the clues. <span>Guess the alien.</span>
            </p>
            <InteractiveDial activating={activating} onPlay={play} reduced={reduced}>
              {dial}
            </InteractiveDial>
            <GameButton
              className={styles.play}
              size="lg"
              trailingIcon={<ArrowRight aria-hidden className="size-5" />}
              disabled={activating}
              onClick={play}
            >
              Play Now
            </GameButton>
            <p className="mt-3 type-body-sm text-muted-foreground">No sign-up required</p>
          </motion.section>
        )}
      </AnimatePresence>
    </main>
  );
}
