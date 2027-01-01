# Approved Product Decisions (`D1–D12`)

All twelve product decisions were **approved** by the product owner in Phase 4C.1. See [docs/GAME_RULES.md](../GAME_RULES.md) for the complete gameplay specification.

| ID  | Topic                                 | Approved Decision                                                                                                                                  | Status   |
| --- | ------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| D1  | **Guest identity mechanism**          | Custom `private.guest_sessions` + secure `HttpOnly` signed cookies & server-side verification.                                                     | Approved |
| D2  | **Progressive hint thresholds**       | 3: Small (`-50`), 5: Detailed (`-75`), 7: Silhouette (`-100`), 9: First letter (`-125`), 10: Game over.                                            | Approved |
| D3  | **Scoring formula**                   | Start `1000`, `-70` incorrect, hint penalties on explicit reveal only, `+250` 1st-attempt win, loss `0`, clamp `0..1250`.                          | Approved |
| D4  | **Leaderboard tie-breakers**          | 1. Higher score, 2. Fewer guesses, 3. Fewer hints, 4. Lower `elapsed_ms` (deterministic tie display: `completed_at ASC, id ASC`).                  | Approved |
| D5  | **Streak calculation strategy**       | Derive from completed `private.game_results` initially; maintained summary deferred to Phase 13.                                                   | Approved |
| D6  | **Midnight UTC rollover**             | Existing daily sessions get a 30-min grace period past `00:00 UTC`; new rounds use the new day; original `challenge_date`/`rule_version` retained. | Approved |
| D7  | **Unlimited session inactivity**      | Expire after **30 days** of inactivity (`last_activity_at`).                                                                                       | Approved |
| D8  | **Guest session inactivity**          | Expire after **30 days** of inactivity (`last_seen_at`).                                                                                           | Approved |
| D9  | **Completed guess history retention** | Retain raw `private.game_guesses` for **90 days** after completion; keep aggregate `game_results`.                                                 | Approved |
| D10 | **Daily challenge generation**        | Rolling **30-day** UTC window; avoid consecutive repeated targets when possible.                                                                   | Approved |
| D11 | **Variable height comparison rule**   | Range-overlap comparison (`[height_cm, height_max_cm]`); return `Unknown` when unreliable.                                                         | Approved |
| D12 | **Insufficient eligible aliens**      | Skip affected dates, mark batch `partial`, and retry missing dates.                                                                                | Approved |

## Additional Approved Rules

- Server-authoritative wall-clock stopwatch (elapsed time does not reduce points).
- Registered daily victories only for global rankings.
- Guest-originated rounds never become globally ranked (`is_guest_origin` is immutable).
- Preserve existing registered results on guest→account conversion conflicts; prevent duplicate rewards.
