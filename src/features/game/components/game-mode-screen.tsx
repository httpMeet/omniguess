'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { motion } from 'motion/react';
import {
  ArrowLeft,
  ArrowRight,
  BarChart3,
  Calendar,
  CircleHelp,
  Flame,
  Hash,
  Infinity as InfinityIcon,
  Lightbulb,
  Repeat,
  Shuffle,
  Sparkles,
  Timer,
  Trophy,
  Users,
} from 'lucide-react';
import { GameButton } from '@/components/shared/game-button';
import { GamePanel } from '@/components/shared/game-panel';
import { StatusBadge } from '@/components/shared/status-badge';
import { HowToPlayDialog } from '@/components/shared/how-to-play-dialog';
import { CollectionArtwork } from '@/features/home/components/artwork/collection-artwork';
import { DailyResetCountdown } from '@/features/game/components/daily-reset-countdown';
import { gameRules, getGameModeById, type GameModeId } from '@/features/game/config/game-rules';
import { useTheme } from '@/hooks/use-theme';
import { useVisualPreferences } from '@/hooks/use-visual-preferences';
import type { CollectionDefinition } from '@/features/home/types/collection';
import styles from './game-mode.module.css';

export function GameModeScreen({ collection }: { collection: CollectionDefinition }) {
  const router = useRouter();
  const { setCollectionTheme } = useTheme();
  const { reduced } = useVisualPreferences();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const [howToPlayOpen, setHowToPlayOpen] = useState(false);

  const dailyMode = getGameModeById('daily');
  const unlimitedMode = getGameModeById('unlimited');

  useEffect(() => {
    setCollectionTheme(collection.themeId);
    const frame = requestAnimationFrame(() => {
      headingRef.current?.focus({ preventScroll: true });
      window.scrollTo(0, 0);
    });
    return () => {
      cancelAnimationFrame(frame);
      setCollectionTheme(null);
    };
  }, [collection.themeId, setCollectionTheme]);

  const handleBack = useCallback(() => {
    router.push('/play');
  }, [router]);

  const handleSelectMode = useCallback(
    (mode: GameModeId) => {
      router.push(`/play/${collection.id}/${mode}`);
    },
    [collection.id, router],
  );

  const metaLabel = collection.isCombined
    ? 'All Eras'
    : collection.releaseYear !== null
      ? String(collection.releaseYear)
      : null;

  return (
    <main className={styles.page} data-view="mode" data-collection={collection.id}>
      <motion.section
        aria-labelledby="game-mode-heading"
        className={styles.container}
        initial={reduced ? false : { opacity: 0, y: 8 }}
        animate={{ opacity: 1, y: 0 }}
        transition={reduced ? { duration: 0 } : { duration: 0.2, ease: [0.2, 0, 0, 1] }}
      >
        <div className={styles.topBar}>
          <GameButton
            variant="ghost"
            size="sm"
            leadingIcon={<ArrowLeft aria-hidden className="size-4" />}
            onClick={handleBack}
            className="text-muted-foreground hover:text-foreground"
          >
            Back to Collections
          </GameButton>
          <GameButton
            variant="ghost"
            size="sm"
            leadingIcon={<CircleHelp aria-hidden className="size-4" />}
            onClick={() => setHowToPlayOpen(true)}
            className="text-muted-foreground hover:text-foreground"
          >
            How to Play
          </GameButton>
        </div>

        <header className={styles.header}>
          <div className={styles.collectionBadgeRow}>
            <span className={styles.compactArtwork}>
              <CollectionArtwork
                artwork={collection.artwork}
                sizes={collection.isCombined ? '84px' : '64px'}
                priority
                className={collection.isCombined ? styles.masterImage : styles.deviceImage}
              />
            </span>
            <div className={styles.collectionIdentity}>
              <span className={styles.collectionName}>{collection.name}</span>
              {metaLabel && <span className={styles.metaChip}>{metaLabel}</span>}
            </div>
          </div>

          <h1 id="game-mode-heading" ref={headingRef} tabIndex={-1} className={styles.title}>
            Choose Your Game Mode
          </h1>
          <p className={styles.subtitle}>
            Take on today&apos;s challenge or practice with unlimited rounds.
          </p>

          <ul className={styles.sharedRulesRow} aria-label="Shared mode rules">
            <li>
              <Hash aria-hidden className="size-3.5 text-highlight" />
              <span>{gameRules.maxGuesses} guesses</span>
            </li>
            <li>
              <Lightbulb aria-hidden className="size-3.5 text-highlight" />
              <span>Optional hints</span>
            </li>
            <li>
              <Timer aria-hidden className="size-3.5 text-highlight" />
              <span>Stopwatch</span>
            </li>
          </ul>
        </header>

        <div className={styles.modeGrid}>
          {/* Daily Challenge Card */}
          <GamePanel variant="highlighted" padding="md" className={styles.modeCard}>
            <div className={styles.cardHeader}>
              <span className={styles.iconFrame} aria-hidden="true">
                <Calendar className="size-5 text-highlight" />
              </span>
              <StatusBadge variant="information">Daily</StatusBadge>
            </div>

            <div className={styles.cardCopy}>
              <h2 className={styles.cardTitle}>{dailyMode.name}</h2>
              <p className={styles.cardDescription}>{dailyMode.description}</p>
            </div>

            <ul className={styles.featureList} aria-label="Daily Challenge details">
              <li>
                <Sparkles aria-hidden className="size-4 text-highlight" />
                <span>One challenge per day</span>
              </li>
              <li>
                <Users aria-hidden className="size-4 text-highlight" />
                <span>Same mystery alien for everyone in the collection</span>
              </li>
              <li>
                <Flame aria-hidden className="size-4 text-highlight" />
                <span>Daily streak tracking</span>
              </li>
              <li>
                <Trophy aria-hidden className="size-4 text-highlight" />
                <span>Global leaderboard for signed-in players</span>
              </li>
            </ul>

            <div className={styles.cardFooter}>
              <DailyResetCountdown />
              <GameButton
                size="lg"
                fullWidth
                trailingIcon={<ArrowRight aria-hidden className="size-4" />}
                onClick={() => handleSelectMode('daily')}
                className={styles.modeActionButton}
              >
                {dailyMode.actionLabel}
              </GameButton>
            </div>
          </GamePanel>

          {/* Unlimited Mode Card */}
          <GamePanel variant="elevated" padding="md" className={styles.modeCard}>
            <div className={styles.cardHeader}>
              <span className={styles.iconFrame} aria-hidden="true">
                <InfinityIcon className="size-5 text-highlight" />
              </span>
              <StatusBadge variant="default">Practice</StatusBadge>
            </div>

            <div className={styles.cardCopy}>
              <h2 className={styles.cardTitle}>{unlimitedMode.name}</h2>
              <p className={styles.cardDescription}>{unlimitedMode.description}</p>
            </div>

            <ul className={styles.featureList} aria-label="Unlimited Mode details">
              <li>
                <InfinityIcon aria-hidden className="size-4 text-highlight" />
                <span>Unlimited rounds</span>
              </li>
              <li>
                <Shuffle aria-hidden className="size-4 text-highlight" />
                <span>Random alien every round</span>
              </li>
              <li>
                <Repeat aria-hidden className="size-4 text-highlight" />
                <span>Instant replay</span>
              </li>
              <li>
                <BarChart3 aria-hidden className="size-4 text-highlight" />
                <span>Personal statistics and local rankings</span>
              </li>
            </ul>

            <div className={styles.cardFooter}>
              <p className={styles.modeNote}>Does not affect daily streaks or global rankings.</p>
              <GameButton
                size="lg"
                variant="secondary"
                fullWidth
                trailingIcon={<ArrowRight aria-hidden className="size-4" />}
                onClick={() => handleSelectMode('unlimited')}
                className={styles.modeActionButton}
              >
                {unlimitedMode.actionLabel}
              </GameButton>
            </div>
          </GamePanel>
        </div>
      </motion.section>

      <HowToPlayDialog open={howToPlayOpen} onOpenChange={setHowToPlayOpen} />
    </main>
  );
}
