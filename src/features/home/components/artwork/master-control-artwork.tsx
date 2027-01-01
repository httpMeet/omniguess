import styles from '../home.module.css';

// Wide cosmic orbital instrument with tilted violet rings, star nodes and prism core.
export function MasterControlArtwork({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 280 150"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={className ? `${styles.artworkSvg} ${className}` : styles.artworkSvg}
    >
      <defs>
        <linearGradient id="mc-metal" x1="0" y1="0" x2="1" y2="1">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.35" stopColor="var(--art-plate)" />
          <stop offset="0.7" stopColor="var(--art-recess)" />
          <stop offset="1" stopColor="var(--art-steel)" />
        </linearGradient>
        <linearGradient id="mc-violet" x1="0.1" y1="0" x2="0.9" y2="1">
          <stop stopColor="var(--foreground)" />
          <stop offset="0.38" stopColor="var(--collection-accent)" />
          <stop
            offset="1"
            stopColor="color-mix(in srgb, var(--collection-accent) 42%, var(--background))"
          />
        </linearGradient>
        <radialGradient id="mc-nebula">
          <stop stopColor="var(--collection-accent)" stopOpacity="0.62" />
          <stop offset="0.48" stopColor="var(--collection-accent)" stopOpacity="0.2" />
          <stop offset="1" stopColor="var(--collection-accent)" stopOpacity="0" />
        </radialGradient>
        <radialGradient id="mc-core-lens">
          <stop stopColor="var(--foreground)" stopOpacity="0.95" />
          <stop offset="0.45" stopColor="var(--collection-accent)" stopOpacity="0.88" />
          <stop offset="1" stopColor="var(--background)" stopOpacity="0.92" />
        </radialGradient>
      </defs>

      {/* Cosmic radial energy aura */}
      <ellipse
        cx="140"
        cy="75"
        rx="116"
        ry="62"
        fill="url(#mc-nebula)"
        className={styles.artGlow}
      />

      {/* Horizontal calibration arms */}
      <line
        x1="16"
        y1="75"
        x2="86"
        y2="75"
        stroke="var(--collection-accent)"
        strokeOpacity="0.45"
        strokeWidth="1.5"
      />
      <line
        x1="194"
        y1="75"
        x2="264"
        y2="75"
        stroke="var(--collection-accent)"
        strokeOpacity="0.45"
        strokeWidth="1.5"
      />
      <polygon
        points="16,75 28,68 32,75 28,82"
        fill="var(--collection-accent)"
        fillOpacity="0.72"
      />
      <polygon
        points="264,75 252,68 248,75 252,82"
        fill="var(--collection-accent)"
        fillOpacity="0.72"
      />

      {/* Three tilted cosmic orbital rings */}
      <g className={styles.artOrbitOuter}>
        <ellipse
          cx="140"
          cy="75"
          rx="108"
          ry="34"
          stroke="var(--collection-accent)"
          strokeOpacity="0.52"
          strokeWidth="1.6"
          strokeDasharray="14 6 3 6"
          transform="rotate(-14 140 75)"
        />
        <circle cx="40" cy="96" r="4.5" fill="var(--foreground)" fillOpacity="0.92" />
        <circle cx="240" cy="54" r="3.5" fill="var(--collection-accent)" />
      </g>

      <g className={styles.artOrbitInner}>
        <ellipse
          cx="140"
          cy="75"
          rx="92"
          ry="28"
          stroke="var(--foreground)"
          strokeOpacity="0.34"
          strokeWidth="1.2"
          transform="rotate(20 140 75)"
        />
        <circle cx="66" cy="52" r="3" fill="var(--palette-classic)" fillOpacity="0.88" />
        <circle cx="212" cy="96" r="3" fill="var(--palette-ultimate-alien)" fillOpacity="0.88" />
      </g>

      {/* Outer astrolabe ring */}
      <circle
        cx="140"
        cy="75"
        r="52"
        fill="var(--art-recess)"
        stroke="url(#mc-metal)"
        strokeWidth="4"
      />
      <circle
        cx="140"
        cy="75"
        r="46"
        pathLength="360"
        stroke="var(--collection-accent)"
        strokeWidth="2.5"
        strokeDasharray="32 13 6 13"
        strokeOpacity="0.85"
      />

      {/* Four era satellite nodes orbiting the core */}
      <circle
        cx="140"
        cy="23"
        r="4"
        fill="var(--palette-classic)"
        stroke="var(--background)"
        strokeWidth="1.2"
      />
      <circle
        cx="192"
        cy="75"
        r="4"
        fill="var(--palette-alien-force)"
        stroke="var(--background)"
        strokeWidth="1.2"
      />
      <circle
        cx="140"
        cy="127"
        r="4"
        fill="var(--palette-ultimate-alien)"
        stroke="var(--background)"
        strokeWidth="1.2"
      />
      <circle
        cx="88"
        cy="75"
        r="4"
        fill="var(--palette-omniverse)"
        stroke="var(--background)"
        strokeWidth="1.2"
      />

      {/* Central cosmic prism core */}
      <circle
        cx="140"
        cy="75"
        r="36"
        fill="url(#mc-core-lens)"
        stroke="var(--collection-accent)"
        strokeWidth="1.5"
      />
      <g className={styles.artCore}>
        <polygon
          points="140,41 169,75 140,109 111,75"
          fill="var(--background)"
          fillOpacity="0.72"
          stroke="var(--foreground)"
          strokeOpacity="0.6"
          strokeWidth="1.2"
        />
        <polygon points="140,49 162,75 140,101 118,75" fill="url(#mc-violet)" />
        <polygon points="140,59 152,75 140,91 128,75" fill="var(--background)" fillOpacity="0.65" />
        <circle cx="140" cy="75" r="5" fill="var(--foreground)" />
      </g>

      {/* Subtle ambient starlight points */}
      <circle cx="52" cy="28" r="1.5" fill="var(--foreground)" fillOpacity="0.7" />
      <circle cx="228" cy="26" r="1.8" fill="var(--foreground)" fillOpacity="0.6" />
      <circle cx="236" cy="118" r="1.5" fill="var(--foreground)" fillOpacity="0.55" />
      <circle cx="48" cy="120" r="1.4" fill="var(--foreground)" fillOpacity="0.5" />
    </svg>
  );
}
