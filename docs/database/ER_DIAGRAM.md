# Entity-Relationship Diagrams

Diagrams are split by domain for readability and strictly match [DATA_DICTIONARY.md](DATA_DICTIONARY.md).

## 1. Overall Architecture

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : "owns"
    PROFILES ||--o| USER_PREFERENCES : "configures (deferrable)"
    AUTH_USERS |o--o{ GAME_SESSIONS : "plays (registered)"
    GUEST_SESSIONS |o--o{ GAME_SESSIONS : "plays (guest)"
    COLLECTIONS ||--o{ ALIEN_COLLECTIONS : "includes (primary)"
    ALIENS ||--o{ ALIEN_COLLECTIONS : "appears in"
    COLLECTIONS ||--o{ DAILY_CHALLENGES : "schedules"
    ALIENS ||--o{ DAILY_CHALLENGES : "daily target"
    DAILY_CHALLENGES |o--o{ GAME_SESSIONS : "daily round"
    GAME_SESSIONS ||--o{ GAME_GUESSES : "records"
    GAME_SESSIONS ||--o{ GAME_HINT_USAGE : "reveals"
    GAME_SESSIONS ||--o| GAME_RESULTS : "completes into"
    PROFILES ||--o{ USER_ACHIEVEMENTS : "unlocks (Ph 13)"
    AUTH_USERS ||--o{ USER_STREAKS : "tracks (Ph 13)"
```

## 2. Player & Identity Relationships

```mermaid
erDiagram
    AUTH_USERS {
        uuid id PK
    }
    PROFILES {
        uuid id PK, FK
        text username UK
        text avatar_url
        timestamptz created_at
    }
    USER_PREFERENCES {
        uuid user_id PK, FK
        text theme_id
        boolean particles
        boolean grid
        boolean glow
        boolean reduce_motion
    }
    GUEST_SESSIONS {
        uuid id PK
        text token_hash UK
        uuid converted_user_id FK
        timestamptz last_seen_at
        timestamptz expires_at
    }

    AUTH_USERS ||--o| PROFILES : "1:0..1"
    PROFILES ||--o| USER_PREFERENCES : "1:0..1"
    AUTH_USERS |o--o{ GUEST_SESSIONS : "optional conversion"
```

## 3. Alien & Collection Relationships

```mermaid
erDiagram
    COLLECTIONS {
        bigint id PK
        text slug UK
        text name
        smallint release_year
        boolean is_combined
        boolean is_available
    }
    ALIENS {
        bigint id PK
        text slug UK
        text display_name
        bigint species_id FK
        bigint home_planet_id FK
        bigint first_appearance_collection_id FK
        bigint base_alien_id FK
        text transformation_type
        numeric height_cm
        numeric height_max_cm
        text height_status
        smallint arm_count
        boolean can_fly
        text eligibility_status
        integer dataset_version
    }
    ALIEN_COLLECTIONS {
        bigint alien_id PK, FK
        bigint collection_id PK, FK
        text appearance_notes
    }
    SPECIES {
        bigint id PK
        text slug UK
        text name UK
    }
    PLANETS {
        bigint id PK
        text slug UK
        text name UK
    }
    COLORS {
        bigint id PK
        text slug UK
        text name UK
    }
    ALIEN_COLORS {
        bigint alien_id PK, FK
        bigint color_id PK, FK
        text role
    }
    ABILITIES {
        bigint id PK
        text slug UK
        text name UK
    }
    ALIEN_ABILITIES {
        bigint alien_id PK, FK
        bigint ability_id PK, FK
    }
    ALIEN_MEDIA {
        bigint id PK
        bigint alien_id FK
        bigint collection_id FK
        text media_type
        text bucket
        text object_path
        boolean is_spoiler_safe
    }
    ALIEN_HINTS {
        bigint id PK
        bigint alien_id FK
        text hint_type
        text content
        boolean is_enabled
    }
    ALIEN_DATASET_REVISIONS {
        integer dataset_version PK
        bigint alien_id PK, FK
        jsonb attribute_snapshot
        jsonb hints_snapshot
        timestamptz published_at
    }

    SPECIES |o--o{ ALIENS : "optional species"
    PLANETS |o--o{ ALIENS : "optional homeworld"
    COLLECTIONS |o--o{ ALIENS : "first appearance"
    ALIENS |o--o{ ALIENS : "optional base variant"
    ALIENS ||--o{ ALIEN_COLLECTIONS : "belongs to"
    COLLECTIONS ||--o{ ALIEN_COLLECTIONS : "contains (primary)"
    ALIENS ||--o{ ALIEN_COLORS : "has"
    COLORS ||--o{ ALIEN_COLORS : "used by"
    ALIENS ||--o{ ALIEN_ABILITIES : "has"
    ABILITIES ||--o{ ALIEN_ABILITIES : "granted to"
    ALIENS ||--o{ ALIEN_MEDIA : "media"
    COLLECTIONS |o--o{ ALIEN_MEDIA : "optional series art"
    ALIENS ||--o{ ALIEN_HINTS : "private hints"
    ALIENS ||--o{ ALIEN_DATASET_REVISIONS : "immutable snapshots"
```

## 4. Gameplay Relationships

```mermaid
erDiagram
    AUTH_USERS {
        uuid id PK
    }
    GUEST_SESSIONS {
        uuid id PK
    }
    COLLECTIONS {
        bigint id PK
    }
    ALIENS {
        bigint id PK
    }
    ALIEN_HINTS {
        bigint id PK
    }
    GAME_RULE_VERSIONS {
        integer version PK
        smallint max_guesses
        jsonb hint_thresholds
        boolean is_active
    }
    DAILY_CHALLENGE_BATCHES {
        bigint id PK
        date start_date_utc
        date end_date_utc
        text status
    }
    DAILY_CHALLENGES {
        bigint id PK
        bigint collection_id FK
        date challenge_date
        bigint target_alien_id FK
        bigint batch_id FK
        boolean is_published
    }
    GAME_SESSIONS {
        uuid id PK
        uuid user_id FK
        uuid guest_session_id FK
        boolean is_anonymized
        boolean is_guest_origin
        bigint collection_id FK
        text mode
        bigint daily_challenge_id FK
        bigint target_alien_id FK
        integer rule_version FK
        integer dataset_version
        text status
        smallint guess_count
        timestamptz started_at
        timestamptz completed_at
        bigint elapsed_ms
    }
    GAME_GUESSES {
        bigint id PK
        uuid session_id FK
        bigint guessed_alien_id FK
        smallint attempt_number
        boolean is_correct
        jsonb comparison_snapshot
        uuid idempotency_key
    }
    GAME_HINT_USAGE {
        bigint id PK
        uuid session_id FK
        bigint hint_id FK
        text hint_type
        timestamptz revealed_at
    }
    GAME_RESULTS {
        uuid id PK
        uuid session_id UK, FK
        uuid user_id FK
        boolean is_anonymized
        boolean is_guest_origin
        boolean is_eligible_for_global
        bigint collection_id FK
        text mode
        date challenge_date
        boolean is_won
        smallint guesses_used
        smallint hints_revealed
        bigint elapsed_ms
        integer final_score
        integer rule_version FK
    }

    AUTH_USERS |o--o{ GAME_SESSIONS : "registered owner"
    GUEST_SESSIONS |o--o{ GAME_SESSIONS : "guest owner"
    COLLECTIONS ||--o{ DAILY_CHALLENGES : "per era"
    ALIENS ||--o{ DAILY_CHALLENGES : "daily target"
    DAILY_CHALLENGE_BATCHES |o--o{ DAILY_CHALLENGES : "optional batch"
    COLLECTIONS ||--o{ GAME_SESSIONS : "collection"
    ALIENS ||--o{ GAME_SESSIONS : "secret target"
    GAME_RULE_VERSIONS ||--o{ GAME_SESSIONS : "governs"
    DAILY_CHALLENGES |o--o{ GAME_SESSIONS : "optional daily link"
    GAME_SESSIONS ||--o{ GAME_GUESSES : "contains"
    ALIENS ||--o{ GAME_GUESSES : "guessed alien"
    GAME_SESSIONS ||--o{ GAME_HINT_USAGE : "records"
    ALIEN_HINTS ||--o{ GAME_HINT_USAGE : "revealed hint"
    GAME_SESSIONS ||--o| GAME_RESULTS : "produces"
    AUTH_USERS |o--o{ GAME_RESULTS : "optional player"
    COLLECTIONS ||--o{ GAME_RESULTS : "collection"
    GAME_RULE_VERSIONS ||--o{ GAME_RESULTS : "scored under"
```

## 5. Rankings & Progression (Deferred — Phase 13)

```mermaid
erDiagram
    PROFILES {
        uuid id PK
    }
    AUTH_USERS {
        uuid id PK
    }
    COLLECTIONS {
        bigint id PK
    }
    ACHIEVEMENTS {
        bigint id PK
        text slug UK
        text name
    }
    USER_ACHIEVEMENTS {
        uuid user_id PK, FK
        bigint achievement_id PK, FK
        timestamptz unlocked_at
    }
    USER_STREAKS {
        uuid user_id PK, FK
        bigint collection_id PK, FK
        integer current_streak
        integer longest_streak
        date last_win_date_utc
    }

    PROFILES ||--o{ USER_ACHIEVEMENTS : "earns"
    ACHIEVEMENTS ||--o{ USER_ACHIEVEMENTS : "awarded to"
    AUTH_USERS ||--o{ USER_STREAKS : "tracks"
    COLLECTIONS ||--o{ USER_STREAKS : "per era"
```
