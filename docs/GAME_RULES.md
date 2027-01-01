# OmniGuess Game Rules

This document records the **approved gameplay rules** for OmniGuess (finalized in Phase 4C.1). Note: these rules govern backend and database design; unimplemented gameplay features are not yet exposed in the UI.

## Approved Decisions (`D1–D12`)

### D1 — Guest Identity

- Custom server-issued guest sessions stored in `private.guest_sessions` using secure `HttpOnly`, `SameSite=Lax`, `Secure` signed cookies and server-side verification.
- Clients never supply raw `guest_session_id` values.

### D2 — Progressive Hints (All Optional)

- **3 incorrect guesses**: Small hint (`-50` points if revealed)
- **5 incorrect guesses**: Detailed hint (`-75` points if revealed)
- **7 incorrect guesses**: Silhouette (`-100` points if revealed)
- **9 incorrect guesses**: First letter (`-125` points if revealed)
- **10 incorrect guesses**: Game over (`final_score = 0`)
- Hints are **never** automatically revealed; only explicitly revealed hints incur penalties.

### D3 — Scoring Formula

| Event                       | Score Effect |
| --------------------------- | ------------ |
| Starting score              | `1000`       |
| Each incorrect guess        | `-70`        |
| Small hint revealed         | `-50`        |
| Detailed hint revealed      | `-75`        |
| Silhouette revealed         | `-100`       |
| First letter revealed       | `-125`       |
| First-attempt victory bonus | `+250`       |
| Lost game                   | `0`          |

- Minimum final score: **`0`**
- Maximum final score: **`1250`** (first-attempt win with 0 hints revealed)
- Elapsed time does **not** directly reduce points.

### D4 — Ranking Tie-Breakers

Competitive ranking order (applied identically across Daily leaderboards):

1. Higher `final_score`
2. Fewer `guesses_used`
3. Fewer `hints_revealed`
4. Lower `elapsed_ms`

If two results are identical on all four criteria, they share the same competitive rank; deterministic display ordering breaks visual ties by `(completed_at ASC, id ASC)` without altering rank.

### D5 — Streaks

- Derive streaks from completed daily `private.game_results` initially.
- Introduce maintained summary table (`private.user_streaks`) only when query volume justifies it (Phase 13).

### D6 — Midnight UTC Rollover

- Existing active daily sessions receive a **maximum 30-minute grace period** after `00:00:00 UTC`.
- New daily sessions started after `00:00:00 UTC` always use the new day's challenge.
- A previous day's session retains its original `challenge_date`, `rule_version`, and `dataset_version`.

### D7 — Unlimited Session Inactivity

- Inactive unlimited sessions expire after **30 days** of inactivity (measured from `last_activity_at`, updated only on real gameplay actions — never passive page refreshes).

### D8 — Guest Identity Inactivity

- Unused guest sessions expire after **30 days** of inactivity (`last_seen_at`).

### D9 — Raw Guess History Retention

- Retain raw `private.game_guesses` history for **90 days** after session completion.
- Preserve non-identifying aggregate historical statistics (`private.game_results`) separately.

### D10 — Daily Challenge Generation

- Rolling **30-day** UTC generation window.
- Avoid consecutive repeated targets per collection when possible.

### D11 — Variable Height Comparisons

- Use **range-overlap comparison** (`[height_cm, height_max_cm]`).
- Return **Unknown** when reliable comparison data is unavailable.

### D12 — Insufficient Eligible Aliens

- Skip affected dates, mark the generation batch `partial` with a safe diagnostic `error_summary`, and retry missing dates on subsequent runs.

## Additional Approved Rules

- **Stopwatch**: Server-authoritative wall-clock stopwatch (`now() - started_at` in `BIGINT` ms) with no countdown timeout.
- **Global Leaderboard Eligibility**: Registered daily **victories** only (`is_eligible_for_global = true`).
- **Guest Origin**: Guest-originated rounds **never** become globally competitive, even after guest→account conversion (`is_guest_origin = true` is immutable).
- **Guest Conversion Conflicts**: Preserve existing registered daily results; never overwrite them with guest rounds; prevent duplicate rewards.
- **Collection Rules**: Every eligible transformation appearing in a series is included; ultimate/variant transformations are separate linked entries; Master Control combines all four primary collections without duplication.
- **Expired/Abandoned Rounds**: Expired and abandoned sessions cannot receive winning results.
