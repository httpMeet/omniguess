# OmniGuess Game Rules

This document records the finalized gameplay rules for OmniGuess alongside configurable proposals awaiting final review.

## Confirmed Rules

### Daily Challenge

- One mystery alien per collection per UTC day.
- Every player within the same collection receives the same mystery alien for that UTC day.
- Maximum of **10 guesses** per daily challenge.
- Optional progressive hints (unlocked after **3** and **5** incorrect guesses).
- Stopwatch tracks completion time **without** a countdown or forced timeout.
- Daily streak tracking.
- Global leaderboard for authenticated players.
- Local rankings for guests.
- Resets daily at **00:00:00 UTC**.

### Unlimited Mode

- Random mystery alien each round.
- Unlimited rounds with immediate replay.
- Maximum of **10 guesses** per round.
- Optional progressive hints (unlocked after **3** and **5** incorrect guesses).
- Stopwatch tracks completion time **without** a countdown or forced timeout.
- Local rankings and personal statistics.
- Does **not** contribute to the global leaderboard.
- Does **not** contribute to daily streaks.

### Collection Eligibility

- Each era collection includes every eligible transformation appearing within that series.
- Ultimate transformations are separate entries.
- **Master Control** combines all four primary collections.
- Cross-series duplicate entries will be deduplicated in Master Control when the alien dataset is introduced.

### Guest Access

- Players can access both Daily Challenge and Unlimited Mode without signing up.
- Guests receive local rankings and local personal statistics.
- Authenticated accounts will enable global daily leaderboard participation and synced streaks in future phases.

### Confirmed Hint Thresholds

- **3 incorrect guesses**: Small hint becomes available (optional).
- **5 incorrect guesses**: Detailed hint becomes available (optional).

### Stopwatch Behavior

- Completion time is measured upward from round start.
- There is no countdown timer and no timeout during gameplay.
- The daily reset countdown shown on the mode selection screen indicates only when the next UTC daily challenge becomes available; it is informational and separate from the gameplay stopwatch.

## Proposed Defaults (Awaiting Final Approval)

The following additional hint thresholds are configured as disabled/unconfirmed defaults in `src/features/game/config/game-rules.ts` and are **hidden from player-facing instructions** until approved:

- **7 incorrect guesses**: Silhouette hint.
- **9 incorrect guesses**: First letter hint.

## Future Server-Side Responsibilities

When backend persistence and gameplay are implemented (Phase 4+):

- Select and protect the daily mystery alien on the server per collection and UTC date.
- Validate session ownership, guesses, and duplicate submissions server-side.
- Enforce hint unlock thresholds on the server before releasing hint content.
- Calculate authoritative scores, streaks, and completion times on the server.
- Restrict global leaderboard writes to verified server results with Supabase RLS.
- Never expose secret answers or private keys to client bundles or responses.
