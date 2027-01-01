import styles from '../home.module.css';

// Retro mechanical octagonal housing with heavy corner bolts and stepped lime core.
export function ClassicArtwork({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 180 140"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={className ? `${styles.artworkSvg} ${className}` : styles.artworkSvg}
    >
      <defs>
        <linearGradient id="classic-metal" x1="0" y1="0" x2="0.3" y2="1">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.32" stopColor="var(--art-plate)" />
          <stop offset="0.68" stopColor="var(--art-recess)" />
          <stop offset="1" stopColor="var(--art-steel)" />
        </linearGradient>
        <linearGradient id="classic-bezel" x1="0.8" y1="0" x2="0.2" y2="1">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.5" stopColor="var(--art-steel)" />
          <stop offset="1" stopColor="var(--art-recess)" />
        </linearGradient>
        <radialGradient id="classic-glow">
          <stop stopColor="var(--collection-accent)" stopOpacity="0.65" />
          <stop offset="0.55" stopColor="var(--collection-accent)" stopOpacity="0.18" />
          <stop offset="1" stopColor="var(--collection-accent)" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="classic-core" x1="0.2" y1="0" x2="0.8" y2="1">
          <stop stopColor="var(--foreground)" stopOpacity="0.92" />
          <stop offset="0.4" stopColor="var(--collection-accent)" />
          <stop
            offset="1"
            stopColor="color-mix(in srgb, var(--collection-accent) 45%, var(--background))"
          />
        </linearGradient>
      </defs>

      {/* Ambient energy halo */}
      <ellipse
        cx="90"
        cy="70"
        rx="64"
        ry="52"
        fill="url(#classic-glow)"
        className={styles.artGlow}
      />

      {/* Heavy side mounting lugs */}
      <rect
        x="20"
        y="54"
        width="16"
        height="32"
        rx="3"
        fill="url(#classic-bezel)"
        stroke="var(--art-recess)"
        strokeWidth="2"
      />
      <rect
        x="144"
        y="54"
        width="16"
        height="32"
        rx="3"
        fill="url(#classic-bezel)"
        stroke="var(--art-recess)"
        strokeWidth="2"
      />
      <rect x="24" y="61" width="6" height="18" rx="1.5" fill="var(--art-recess)" />
      <rect x="150" y="61" width="6" height="18" rx="1.5" fill="var(--art-recess)" />
      <line
        x1="27"
        y1="64"
        x2="27"
        y2="76"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />
      <line
        x1="153"
        y1="64"
        x2="153"
        y2="76"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />

      {/* Octagonal chunky armored chassis */}
      <polygon
        points="58,16 122,16 146,40 146,100 122,124 58,124 34,100 34,40"
        fill="url(#classic-metal)"
        stroke="var(--art-edge)"
        strokeOpacity="0.55"
        strokeWidth="2"
      />
      <polygon
        points="62,23 118,23 139,44 139,96 118,117 62,117 41,96 41,44"
        fill="var(--art-recess)"
        stroke="var(--art-steel)"
        strokeWidth="1.5"
      />

      {/* Four bolted corner plates */}
      {[
        [52, 34],
        [128, 34],
        [52, 106],
        [128, 106],
      ].map(([cx, cy]) => (
        <g key={`${cx}-${cy}`}>
          <circle
            cx={cx}
            cy={cy}
            r="6.5"
            fill="var(--art-steel)"
            stroke="var(--art-recess)"
            strokeWidth="1.5"
          />
          <circle cx={cx} cy={cy} r="4" fill="url(#classic-bezel)" />
          <line
            x1={cx - 2.2}
            y1={cy + 1.5}
            x2={cx + 2.2}
            y2={cy - 1.5}
            stroke="var(--art-recess)"
            strokeWidth="1.5"
          />
        </g>
      ))}

      {/* Stepped mechanical dial ring */}
      <circle
        cx="90"
        cy="70"
        r="39"
        fill="var(--art-plate)"
        stroke="var(--art-edge)"
        strokeOpacity="0.4"
        strokeWidth="1.5"
      />
      <circle
        cx="90"
        cy="70"
        r="34"
        fill="var(--art-recess)"
        stroke="var(--collection-accent)"
        strokeOpacity="0.45"
        strokeWidth="1.5"
      />
      <g className={styles.artMechanism}>
        <circle
          cx="90"
          cy="70"
          r="30"
          pathLength="36"
          stroke="var(--collection-accent)"
          strokeWidth="4"
          strokeDasharray="2 4"
          strokeOpacity="0.82"
        />
      </g>

      {/* Recessed viewport and twin mechanical shutters */}
      <circle
        cx="90"
        cy="70"
        r="24"
        fill="var(--background)"
        stroke="var(--art-steel)"
        strokeWidth="2"
      />
      <path
        d="M68 70A22 22 0 0 1 90 48V60A10 10 0 0 0 80 70Z"
        fill="url(#classic-metal)"
        opacity="0.92"
      />
      <path
        d="M112 70A22 22 0 0 1 90 92V80A10 10 0 0 0 100 70Z"
        fill="url(#classic-metal)"
        opacity="0.92"
      />

      {/* Central stepped retro energy node */}
      <g className={styles.artCore}>
        <g transform="rotate(45 90 70)">
          <rect
            x="78"
            y="58"
            width="24"
            height="24"
            rx="5"
            fill="var(--art-recess)"
            stroke="var(--collection-accent)"
            strokeWidth="1.5"
          />
          <rect x="81" y="61" width="18" height="18" rx="3" fill="url(#classic-core)" />
        </g>
        <circle cx="90" cy="70" r="4" fill="var(--foreground)" fillOpacity="0.9" />
      </g>

      {/* Top/bottom technical vents */}
      <path
        d="M74 16V21M90 16V22M106 16V21"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
        strokeOpacity="0.7"
      />
      <path
        d="M74 118V124M90 118V124M106 118V124"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
        strokeOpacity="0.7"
      />
    </svg>
  );
}
