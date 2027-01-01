export type GameModeId = 'daily' | 'unlimited';

export type HintThresholdConfig = {
  readonly afterIncorrectGuesses: number;
  readonly id: 'small-hint' | 'detailed-hint' | 'silhouette' | 'first-letter';
  readonly label: string;
  readonly description: string;
  readonly confirmed: boolean;
};

export type GameModeConfig = {
  readonly id: GameModeId;
  readonly name: string;
  readonly badgeLabel: string;
  readonly description: string;
  readonly actionLabel: string;
  readonly contributesToGlobalLeaderboard: boolean;
  readonly contributesToDailyStreak: boolean;
};

export const gameModes: readonly GameModeConfig[] = [
  {
    id: 'daily',
    name: 'Daily Challenge',
    badgeLabel: 'Daily Challenge',
    description: 'One mystery alien. Ten guesses. A new challenge every day.',
    actionLabel: 'Play Daily',
    contributesToGlobalLeaderboard: true,
    contributesToDailyStreak: true,
  },
  {
    id: 'unlimited',
    name: 'Unlimited Mode',
    badgeLabel: 'Practice',
    description:
      'Practice your alien knowledge with unlimited rounds and a fresh challenge every time.',
    actionLabel: 'Play Unlimited',
    contributesToGlobalLeaderboard: false,
    contributesToDailyStreak: false,
  },
] as const;

export const hintThresholds: readonly HintThresholdConfig[] = [
  {
    afterIncorrectGuesses: 3,
    id: 'small-hint',
    label: 'Small hint',
    description: 'After 3 incorrect guesses, a small hint becomes available.',
    confirmed: true,
  },
  {
    afterIncorrectGuesses: 5,
    id: 'detailed-hint',
    label: 'Detailed hint',
    description: 'After 5 incorrect guesses, a detailed hint becomes available.',
    confirmed: true,
  },
  {
    afterIncorrectGuesses: 7,
    id: 'silhouette',
    label: 'Silhouette',
    description: 'After 7 incorrect guesses, a silhouette hint becomes available.',
    confirmed: false,
  },
  {
    afterIncorrectGuesses: 9,
    id: 'first-letter',
    label: 'First letter',
    description: 'After 9 incorrect guesses, the first letter becomes available.',
    confirmed: false,
  },
] as const;

export const confirmedHintThresholds = hintThresholds.filter((hint) => hint.confirmed);

export const gameRules = {
  supportedModes: gameModes,
  maxGuesses: 10,
  gameOverAfterIncorrectGuesses: 10,
  dailyResetTimezone: 'UTC' as const,
  stopwatchEnabled: true,
  countdownGameLimitEnabled: false,
  guestAccessEnabled: true,
  optionalHintsEnabled: true,
  hints: hintThresholds,
} as const;

const modeIds = gameModes.map((mode) => mode.id);

export function isGameModeId(value: unknown): value is GameModeId {
  return modeIds.some((id) => value === id);
}

export function getGameModeById(id: GameModeId): GameModeConfig {
  const mode = gameModes.find((entry) => entry.id === id);
  if (!mode) {
    throw new Error(`Unknown game mode: ${id}`);
  }
  return mode;
}
