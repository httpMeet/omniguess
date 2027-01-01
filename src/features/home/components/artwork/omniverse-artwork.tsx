import styles from '../home.module.css';

// Asymmetrical comic-inspired angled chassis with bold yellow-green accents.
export function OmniverseArtwork({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 180 140"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={className ? `${styles.artworkSvg} ${className}` : styles.artworkSvg}
    >
      <defs>
        <linearGradient id="ov-frame" x1="0" y1="0" x2="1" y2="0.85">
          <stop stopColor="var(--art-edge)" />
          <stop offset="0.38" stopColor="var(--art-plate)" />
          <stop offset="0.75" stopColor="var(--art-recess)" />
          <stop offset="1" stopColor="var(--art-steel)" />
        </linearGradient>
        <linearGradient id="ov-energy" x1="0" y1="0" x2="1" y2="1">
          <stop stopColor="var(--foreground)" stopOpacity="0.92" />
          <stop offset="0.42" stopColor="var(--collection-accent)" />
          <stop
            offset="1"
            stopColor="color-mix(in srgb, var(--collection-accent) 42%, var(--background))"
          />
        </linearGradient>
        <radialGradient id="ov-glow">
          <stop stopColor="var(--collection-accent)" stopOpacity="0.6" />
          <stop offset="0.54" stopColor="var(--collection-accent)" stopOpacity="0.18" />
          <stop offset="1" stopColor="var(--collection-accent)" stopOpacity="0" />
        </radialGradient>
      </defs>

      <ellipse cx="90" cy="70" rx="62" ry="48" fill="url(#ov-glow)" className={styles.artGlow} />

      {/* Offset background energy slash bars */}
      <polygon
        points="24,38 56,22 62,33 30,49"
        fill="var(--collection-accent)"
        fillOpacity="0.32"
      />
      <polygon
        points="118,108 156,88 162,99 124,119"
        fill="var(--collection-accent)"
        fillOpacity="0.32"
      />
      <polygon
        points="20,66 36,60 40,94 24,100"
        fill="url(#ov-frame)"
        stroke="var(--art-edge)"
        strokeOpacity="0.35"
        strokeWidth="1.2"
      />

      {/* Bold asymmetrical skewed main casing */}
      <polygon
        points="48,22 142,14 150,94 118,124 34,114"
        fill="url(#ov-frame)"
        stroke="var(--art-edge)"
        strokeOpacity="0.62"
        strokeWidth="2"
      />
      <polygon
        points="56,31 133,24 140,89 114,114 44,105"
        fill="var(--art-recess)"
        stroke="var(--art-steel)"
        strokeWidth="1.5"
      />

      {/* Comic-inspired angular corner block */}
      <polygon
        points="116,16 142,14 146,42 126,38"
        fill="var(--collection-accent)"
        fillOpacity="0.88"
      />
      <polygon
        points="34,114 68,118 62,102 42,98"
        fill="var(--collection-accent)"
        fillOpacity="0.8"
      />

      {/* Stepped inner energy viewport */}
      <g className={styles.artMechanism}>
        <polygon
          points="62,39 124,34 130,83 108,103 54,96"
          stroke="var(--collection-accent)"
          strokeWidth="2.5"
          strokeDasharray="18 6 6 6"
          strokeOpacity="0.8"
        />
      </g>

      {/* Offset energetic core polygon */}
      <polygon
        points="68,47 118,42 122,79 102,96 60,90"
        fill="var(--background)"
        stroke="var(--art-steel)"
        strokeWidth="1.5"
      />
      <polygon
        points="75,54 111,50 114,76 99,88 69,84"
        fill="url(#ov-energy)"
        className={styles.artCore}
      />

      {/* Crisp diagonal graphic accents */}
      <polygon points="77,58 92,56 80,82 69,81" fill="var(--background)" fillOpacity="0.65" />
      <circle cx="101" cy="69" r="5" fill="var(--foreground)" fillOpacity="0.92" />

      {/* Technical tick marks on top edge */}
      <line x1="68" y1="20" x2="70" y2="29" stroke="var(--collection-accent)" strokeWidth="2.5" />
      <line x1="80" y1="19" x2="82" y2="28" stroke="var(--collection-accent)" strokeWidth="2.5" />
      <line
        x1="92"
        y1="18"
        x2="94"
        y2="27"
        stroke="var(--foreground)"
        strokeWidth="2.5"
        strokeOpacity="0.7"
      />
    </svg>
  );
}
