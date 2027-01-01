export const themes = [
  { id: 'default', name: 'Default', description: 'Neon green on near-black surfaces.' },
  { id: 'classic', name: 'Classic', description: 'Retro lime on deep forest green.' },
  { id: 'alien-force', name: 'Alien Force', description: 'Cool emerald on dark jade.' },
  { id: 'ultimate-alien', name: 'Ultimate Alien', description: 'Electric cyan on midnight blue.' },
  { id: 'omniverse', name: 'Omniverse', description: 'Yellow-green on dark olive.' },
  { id: 'master-control', name: 'Master Control', description: 'Bright violet on deep plum.' },
] as const;

export type ThemeId = (typeof themes)[number]['id'];
export type ThemeMode = 'auto' | 'manual';

export const themeKey = 'omniguess.theme';
const ids = themes.map(({ id }) => id);

export function isThemeId(value: unknown): value is ThemeId {
  return ids.some((id) => value === id);
}

const routeThemes: Record<string, ThemeId> = {
  '/play/classic': 'classic',
  '/play/alien-force': 'alien-force',
  '/play/ultimate-alien': 'ultimate-alien',
  '/play/omniverse': 'omniverse',
  '/play/master-control': 'master-control',
};

// Only static, application-owned values enter this CSP-hashable script.
export const themeScript = `(()=>{try{const s=JSON.parse(localStorage.getItem('${themeKey}'));const m=${JSON.stringify(routeThemes)};const id=${JSON.stringify(ids)}.includes(s)?s:m[location.pathname];if(id)document.documentElement.dataset.theme=id}catch{}})()`;
