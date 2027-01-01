# Game Lifecycle, Idempotency & Concurrency

## Session State Machine

```mermaid
stateDiagram-v2
    [*] --> active : Start round
    active --> won : Correct guess
    active --> lost : Max incorrect guesses reached
    active --> abandoned : Player abandons (proposed)
    active --> expired : Policy or account deletion expiration
    won --> [*]
    lost --> [*]
    abandoned --> [*]
    expired --> [*]
```

All transitions are strictly one-way from `active`. Terminal states reject further guesses, hints, abandonments, and expirations.

## Concurrency & Session Locking

Every state-mutating operation acquires a row-level lock (`SELECT ... FROM private.game_sessions WHERE id = p_session_id FOR UPDATE`) before validating or writing:

- **Guess submission**
- **Hint revelation** (guaranteed impossible after completion)
- **Round completion**
- **Abandonment / expiration** (mutually exclusive with completion — first transaction to commit wins; the second receives a typed conflict error)

Simultaneous requests from multiple browser tabs serialize cleanly on the session lock, preventing duplicate attempt numbers or exceeding `rule_version.max_guesses`.

## Guess Submission Sequence (Exact 13-Step Atomic Ordering)

1. Authenticate user or verify signed `HttpOnly` guest cookie on the server.
2. Verify session ownership (`user_id` or `guest_session_id` matches caller; `is_anonymized = false`).
3. Lock the session row (`SELECT ... FOR UPDATE`).
4. Check if `idempotency_key` already exists in `private.game_guesses` for this `session_id`.
5. If found, verify request payload matches the recorded `guessed_alien_id`.
6. **Matching retry**: return the stored **`response_snapshot`** verbatim from `private.game_guesses` — **never** reconstruct from the session's current terminal status (so retrying an earlier incorrect guess never leaks a later winning answer!).
7. **Conflicting retry** (same `idempotency_key`, different `guessed_alien_id`): reject with HTTP `409 Conflict`.
8. Validate `status = 'active'` AND not past expiration (`daily`: `challenge_date + 1 day + 30 minutes UTC` grace period; `unlimited`: `last_activity_at + 30 days`).
9. Validate `guess_count < rule_version.max_guesses`, guessed alien is eligible in `session.dataset_version` (`private.alien_dataset_revisions`), and alien has not already been guessed in this session.
10. Compute attribute comparison server-side using `private.alien_dataset_revisions`, build the safe `response_snapshot`, and `INSERT` into `private.game_guesses`.
11. `UPDATE private.game_sessions` (`guess_count = guess_count + 1`, `last_activity_at = now()`; if correct or limit reached, set `status = 'won' | 'lost'`, `completed_at = now()`, `elapsed_ms = floor(extract(epoch from (now() - started_at)) * 1000)` as `BIGINT`).
12. If terminal (`won` or `lost`), compute authoritative score (`D3`: start `1000`, `-70` incorrect, explicit hint penalties, `+250` 1st-attempt win, loss `0`, clamp `0..1250`) and `INSERT` immutable summary into `private.game_results` copying `is_guest_origin` and computing `is_eligible_for_global`.
13. `COMMIT` atomically and return `response_snapshot` (`target_alien_id` included **only** when terminal).

## Guest Conversion Conflict Rules

- Preserve existing registered daily results; **never** overwrite an existing registered daily round.
- Never transfer conflicting guest rounds into competitive ownership.
- Keep `is_guest_origin = true` permanently (guest-originated rounds never enter global rankings).
- Prevent duplicate rewards or streak updates during conversion.

## Idempotent Daily Game Creation (Race Handling)

```mermaid
sequenceDiagram
    actor TabA as Tab A / Request 1
    actor TabB as Tab B / Request 2
    participant DB as private.game_sessions

    TabA->>DB: INSERT daily session (ON CONFLICT DO NOTHING)
    TabB->>DB: INSERT daily session (ON CONFLICT DO NOTHING)
    Note over DB: Partial UNIQUE index guarantees exactly 1 row
    DB-->>TabA: Created row (or existing)
    DB-->>TabB: Conflict -> SELECT existing row
    TabA-->>TabA: Return active/completed session
    TabB-->>TabB: Return exact same session
```

- **Hint reveal idempotency**: `UNIQUE (session_id, hint_type)` ensures retrying a reveal returns the already-unlocked hint without double-recording usage.
- **Server-authoritative elapsed time**: Computed exclusively inside PostgreSQL as `BIGINT` milliseconds (`now() - started_at`); client clocks are never trusted.

## Daily Challenge Batch Generation

```mermaid
sequenceDiagram
    participant Gen as Batch Runner / Admin (Future)
    participant DB as private.daily_challenges

    Gen->>DB: Optional batch log row (status='pending')
    loop Each available collection + UTC date (30-day rolling window)
        Gen->>DB: Skip if published row exists (never overwrite!)
        Gen->>DB: Pick eligible alien avoiding previous UTC day target
        Gen->>DB: INSERT ON CONFLICT (collection_id, challenge_date) DO NOTHING
    end
    Gen->>DB: Update batch status ('completed' | 'partial' | 'failed')
```
