export const entrances = {
  fadeIn: { opacity: 0 },
  fadeUp: { opacity: 0.8, y: 6 },
  scaleIn: { opacity: 0, scale: 0.97 },
  dialog: { opacity: 0, scale: 0.96, y: 4 },
  menu: { opacity: 0, y: -4 },
};

export const interactions = {
  hover: { y: -2 },
  press: { scale: 0.98 },
};

// Motion accepts seconds, while the shared duration tokens are in ms.
export function motionDuration(speed: 'fast' | 'normal' | 'slow' | 'cinematic') {
  const token = getComputedStyle(document.documentElement)
    .getPropertyValue('--duration-' + speed)
    .trim();
  return parseFloat(token) / (token.endsWith('ms') ? 1000 : 1);
}
