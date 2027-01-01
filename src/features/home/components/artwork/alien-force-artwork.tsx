import styles from '../home.module.css';

// Sleek symmetrical vertical emitter frame with emerald energy channels.
export function AlienForceArtwork({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 180 140"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={className ? `${styles.artworkSvg} ${className}` : styles.artworkSvg}
    >
      <defs>
        <linearGradient id="af-shell" x1="0" y1="0" x2="1" y2="1">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.35" stopColor="var(--art-plate)" />
          <stop offset="0.72" stopColor="var(--art-recess)" />
          <stop offset="1" stopColor="var(--art-steel)" />
        </linearGradient>
        <linearGradient id="af-channel" x1="0" y1="0" x2="0" y2="1">
          <stop stopColor="var(--foreground)" stopOpacity="0.85" />
          <stop offset="0.45" stopColor="var(--collection-accent)" />
          <stop
            offset="1"
            stopColor="color-mix(in srgb, var(--collection-accent) 40%, var(--background))"
          />
        </linearGradient>
        <radialGradient id="af-glow">
          <stop stopColor="var(--collection-accent)" stopOpacity="0.62" />
          <stop offset="0.5" stopColor="var(--collection-accent)" stopOpacity="0.18" />
          <stop offset="1" stopColor="var(--collection-accent)" stopOpacity="0" />
        </radialGradient>
      </defs>

      <ellipse cx="90" cy="70" rx="58" ry="50" fill="url(#af-glow)" className={styles.artGlow} />

      {/* Symmetrical swept wing arcs */}
      <path
        d="M52 28C32 45 26 60 26 70C26 80 32 95 52 112L60 99C46 88 42 78 42 70C42 62 46 52 60 41Z"
        fill="url(#af-shell)"
        stroke="var(--art-edge)"
        strokeOpacity="0.4"
        strokeWidth="1.2"
      />
      <path
        d="M128 28C148 45 154 60 154 70C154 80 148 95 128 112L120 99C134 88 138 78 138 70C138 62 134 52 120 41Z"
        fill="url(#af-shell)"
        stroke="var(--art-edge)"
        strokeOpacity="0.4"
        strokeWidth="1.2"
      />

      {/* Emerald wing channel inlays */}
      <path
        d="M49 38C36 50 33 62 33 70C33 78 36 90 49 102"
        stroke="var(--collection-accent)"
        strokeWidth="2.4"
        strokeLinecap="round"
        strokeOpacity="0.85"
      />
      <path
        d="M131 38C144 50 147 62 147 70C147 78 144 90 131 102"
        stroke="var(--collection-accent)"
        strokeWidth="2.4"
        strokeLinecap="round"
        strokeOpacity="0.85"
      />

      {/* Elongated hexagonal main housing */}
      <polygon
        points="90,12 124,38 124,102 90,128 56,102 56,38"
        fill="url(#af-shell)"
        stroke="var(--art-edge)"
        strokeOpacity="0.6"
        strokeWidth="1.8"
      />
      <polygon
        points="90,20 116,42 116,98 90,120 64,98 64,42"
        fill="var(--art-recess)"
        stroke="var(--art-steel)"
        strokeWidth="1.2"
      />

      {/* Inner symmetrical emerald conduit frame */}
      <polygon
        points="90,29 108,47 108,93 90,111 72,93 72,47"
        fill="var(--background)"
        stroke="var(--collection-accent)"
        strokeOpacity="0.58"
        strokeWidth="1.5"
      />

      {/* Vertical energy rails */}
      <line
        x1="90"
        y1="24"
        x2="90"
        y2="42"
        stroke="var(--collection-accent)"
        strokeWidth="3"
        strokeLinecap="round"
      />
      <line
        x1="90"
        y1="98"
        x2="90"
        y2="116"
        stroke="var(--collection-accent)"
        strokeWidth="3"
        strokeLinecap="round"
      />

      {/* Central sleek diamond emitter */}
      <g className={styles.artMechanism}>
        <path
          d="M68 70H79M101 70H112"
          stroke="var(--collection-accent)"
          strokeWidth="2"
          strokeLinecap="round"
        />
      </g>
      <polygon
        points="90,44 106,70 90,96 74,70"
        fill="url(#af-channel)"
        className={styles.artCore}
      />
      <polygon points="90,54 98,70 90,86 82,70" fill="var(--background)" fillOpacity="0.72" />
      <polygon points="90,60 94,70 90,80 86,70" fill="var(--foreground)" fillOpacity="0.92" />
    </svg>
  );
}
