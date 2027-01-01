import styles from './home.module.css';

// All repeated mechanical parts share the center of the 360-unit viewBox.
const quadrants = [0, 90, 180, 270];
const facets = [0, 60, 120, 180, 240, 300];

export function DialRings() {
  return (
    <svg
      viewBox="-180 -180 360 360"
      aria-hidden="true"
      focusable="false"
      fill="none"
      className={styles.rings}
    >
      <defs>
        <linearGradient id="case" x1="0" y1="0" x2=".25" y2="1">
          <stop stopColor="var(--edge)" />
          <stop offset=".12" stopColor="var(--steel)" />
          <stop offset=".44" stopColor="var(--plate)" />
          <stop offset=".66" stopColor="var(--recess)" />
          <stop offset=".9" stopColor="var(--steel)" />
          <stop offset="1" stopColor="var(--plate)" />
        </linearGradient>
        <linearGradient id="bevel" x1="0" y1="0" x2=".8" y2="1">
          <stop stopColor="var(--edge)" />
          <stop offset=".37" stopColor="var(--plate)" />
          <stop offset=".62" stopColor="var(--recess)" />
          <stop offset="1" stopColor="var(--steel)" />
        </linearGradient>
        <radialGradient id="lens">
          <stop stopColor="var(--core)" />
          <stop offset=".82" stopColor="var(--background)" />
          <stop offset="1" stopColor="var(--plate)" />
        </radialGradient>
        <radialGradient id="energy">
          <stop stopColor="var(--highlight)" stopOpacity=".55" />
          <stop offset=".55" stopColor="var(--primary)" stopOpacity=".36" />
          <stop offset="1" stopColor="var(--primary)" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="prism" x1=".3" x2=".7" y1="0" y2="1">
          <stop stopColor="var(--foreground)" />
          <stop offset=".34" stopColor="var(--highlight)" />
          <stop offset="1" stopColor="var(--primary)" />
        </linearGradient>
        <g id="dial-bracket">
          <path
            d="M-30 -151 -24 -162 Q0 -166 24 -162 L30 -151 21 -134H-21Z"
            fill="url(#case)"
            stroke="var(--recess)"
            strokeWidth="2"
          />
          <path d="M-20 -154H20L15 -141H-15Z" fill="var(--recess)" stroke="var(--steel)" />
          <path d="M-12 -148H12" stroke="var(--primary)" strokeWidth="3" />
          <path d="M-10 -147H10" stroke="var(--highlight)" strokeWidth=".7" />
        </g>
        <g id="dial-fastener">
          <circle cy="-146" r="5.5" fill="var(--recess)" stroke="var(--steel)" />
          <circle cy="-146" r="3.6" fill="url(#case)" />
          <path d="M-2 -144 2 -148" stroke="var(--recess)" strokeWidth="1.5" />
        </g>
      </defs>
      {/* Calibration scale and machined outer housing */}
      <circle r="172" stroke="var(--primary)" strokeOpacity=".24" strokeDasharray="3 5" />
      <g className={styles.rotor}>
        <circle
          r="169"
          pathLength="360"
          stroke="var(--highlight)"
          strokeOpacity=".62"
          strokeDasharray="24 4 2 4 2 54"
        />
        <circle
          r="175"
          pathLength="360"
          stroke="var(--primary)"
          strokeWidth="3"
          strokeDasharray="1 29"
        />
      </g>
      <circle r="161" fill="var(--recess)" stroke="url(#case)" strokeWidth="2" />
      <circle r="156" fill="url(#bevel)" stroke="var(--steel)" />
      <circle r="150" stroke="var(--recess)" strokeWidth="2" />
      <circle r="144" stroke="var(--edge)" strokeOpacity=".27" strokeWidth="8" />
      <circle r="138" fill="var(--recess)" stroke="url(#case)" strokeWidth="3" />
      {quadrants.map((angle) => (
        <g key={angle} transform={`rotate(${angle})`}>
          <use href="#dial-bracket" />
          <use href="#dial-fastener" transform="rotate(45)" />
          <path
            d="M-81 -121l-5 -7M81 -121l5 -7M-75 -125l-5 -7M75 -125l5 -7"
            stroke="var(--recess)"
            strokeWidth="3"
          />
        </g>
      ))}
      {/* Recessed light channels */}
      <g className={styles.channels}>
        <circle
          r="125"
          pathLength="360"
          stroke="var(--primary)"
          strokeOpacity=".2"
          strokeWidth="16"
          strokeDasharray="50 10"
          transform="rotate(5)"
        />
        <circle
          r="125"
          pathLength="360"
          stroke="var(--primary)"
          strokeWidth="8"
          strokeDasharray="36 2 7 2 3 10"
          transform="rotate(5)"
        />
        <circle
          r="127"
          pathLength="360"
          stroke="var(--highlight)"
          strokeWidth="1.5"
          strokeDasharray="36 2 7 2 3 10"
          transform="rotate(5)"
        />
      </g>
      <circle r="114" fill="url(#case)" stroke="var(--steel)" />
      <circle r="110" fill="var(--recess)" />
      <circle r="103" stroke="var(--edge)" strokeDasharray="1 2" strokeWidth="6" pathLength="360" />
      <circle
        r="103"
        stroke="var(--foreground)"
        strokeOpacity=".78"
        strokeDasharray="1 14"
        strokeWidth="10"
        pathLength="360"
      />
      <circle r="95" fill="url(#bevel)" stroke="var(--plate)" />
      <circle r="89" fill="var(--recess)" stroke="var(--edge)" strokeOpacity=".55" />
      {facets.map((angle) => (
        <path
          key={angle}
          transform={`rotate(${angle})`}
          d="M-5 -96H5L0 -90Z"
          fill="var(--highlight)"
        />
      ))}
      {/* Core lens and three chamfered facets of a right-pointing prism */}
      <circle r="82" fill="url(#lens)" stroke="var(--primary)" strokeWidth="1.5" />
      <circle r="78" stroke="var(--primary)" strokeOpacity=".28" />
      <circle r="73" fill="url(#energy)" className={styles.pulse} />
      <circle r="80" fill="url(#energy)" className={styles.charge} />
      <g className={styles.core}>
        <path d="M-25 -49 54 -3 26 -3 -12 -25Z" fill="url(#prism)" />
        <path d="M-25 49 54 3 26 3 -12 25Z" fill="var(--primary)" />
        <path d="M-31 -46 -17 -22V22L-31 46Z" fill="var(--highlight)" />
        <path d="M-10 -17 19 0 -10 17Z" fill="url(#prism)" />
      </g>
      <path
        d="M-68 -24A72 72 0 0 1 45 -56"
        stroke="var(--foreground)"
        strokeWidth="2"
        strokeOpacity=".12"
      />
    </svg>
  );
}
