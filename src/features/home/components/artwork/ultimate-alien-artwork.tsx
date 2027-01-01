import styles from '../home.module.css';

// Advanced angular armored chevron module with cyan energy core and layered fins.
export function UltimateAlienArtwork({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 180 140"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={className ? `${styles.artworkSvg} ${className}` : styles.artworkSvg}
    >
      <defs>
        <linearGradient id="ua-armor" x1="0.1" y1="0" x2="0.9" y2="1">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.3" stopColor="var(--art-steel)" />
          <stop offset="0.6" stopColor="var(--art-plate)" />
          <stop offset="1" stopColor="var(--art-recess)" />
        </linearGradient>
        <linearGradient id="ua-cyan" x1="0.2" y1="0" x2="0.8" y2="1">
          <stop stopColor="var(--foreground)" />
          <stop offset="0.4" stopColor="var(--collection-accent)" />
          <stop
            offset="1"
            stopColor="color-mix(in srgb, var(--collection-accent) 35%, var(--background))"
          />
        </linearGradient>
        <radialGradient id="ua-glow">
          <stop stopColor="var(--collection-accent)" stopOpacity="0.68" />
          <stop offset="0.52" stopColor="var(--collection-accent)" stopOpacity="0.2" />
          <stop offset="1" stopColor="var(--collection-accent)" stopOpacity="0" />
        </radialGradient>
      </defs>

      <ellipse cx="90" cy="70" rx="64" ry="50" fill="url(#ua-glow)" className={styles.artGlow} />

      {/* Outer angular stabilizer fins */}
      <polygon
        points="18,48 48,26 56,42 32,64"
        fill="url(#ua-armor)"
        stroke="var(--art-recess)"
        strokeWidth="1.5"
      />
      <polygon
        points="162,48 132,26 124,42 148,64"
        fill="url(#ua-armor)"
        stroke="var(--art-recess)"
        strokeWidth="1.5"
      />
      <polygon
        points="24,94 52,114 58,98 38,80"
        fill="url(#ua-armor)"
        stroke="var(--art-recess)"
        strokeWidth="1.5"
      />
      <polygon
        points="156,94 128,114 122,98 142,80"
        fill="url(#ua-armor)"
        stroke="var(--art-recess)"
        strokeWidth="1.5"
      />

      {/* Angular fin energy slits */}
      <line
        x1="27"
        y1="50"
        x2="46"
        y2="36"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />
      <line
        x1="153"
        y1="50"
        x2="134"
        y2="36"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />
      <line
        x1="33"
        y1="92"
        x2="50"
        y2="104"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />
      <line
        x1="147"
        y1="92"
        x2="130"
        y2="104"
        stroke="var(--collection-accent)"
        strokeWidth="2"
        strokeLinecap="round"
      />

      {/* Main layered armored shield */}
      <polygon
        points="90,14 136,42 126,104 90,126 54,104 44,42"
        fill="url(#ua-armor)"
        stroke="var(--art-edge)"
        strokeOpacity="0.58"
        strokeWidth="1.8"
      />
      <polygon
        points="90,22 126,45 118,98 90,117 62,98 54,45"
        fill="var(--art-recess)"
        stroke="var(--collection-accent)"
        strokeOpacity="0.4"
        strokeWidth="1.2"
      />

      {/* Technical targeting reticle */}
      <g className={styles.artMechanism}>
        <polygon
          points="90,32 118,49 112,92 90,108 68,92 62,49"
          stroke="var(--collection-accent)"
          strokeWidth="1.2"
          strokeDasharray="6 4"
          strokeOpacity="0.72"
        />
      </g>

      {/* Evolved triangular energy core */}
      <polygon
        points="90,39 116,86 64,86"
        fill="var(--background)"
        stroke="var(--collection-accent)"
        strokeWidth="2"
      />
      <polygon points="90,46 109,82 71,82" fill="url(#ua-cyan)" className={styles.artCore} />
      <polygon points="90,56 100,77 80,77" fill="var(--background)" fillOpacity="0.78" />
      <polygon points="90,63 95,74 85,74" fill="var(--foreground)" fillOpacity="0.95" />

      {/* Precision crown chevrons */}
      <polyline
        points="74,28 90,19 106,28"
        stroke="var(--collection-accent)"
        strokeWidth="2.2"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <polyline
        points="76,107 90,114 104,107"
        stroke="var(--collection-accent)"
        strokeWidth="1.8"
        strokeLinecap="round"
        strokeLinejoin="round"
        strokeOpacity="0.8"
      />
    </svg>
  );
}
