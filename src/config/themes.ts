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
  classic: 'classic',
  'alien-force': 'alien-force',
  'ultimate-alien': 'ultimate-alien',
  omniverse: 'omniverse',
  'master-control': 'master-control',
};

// Only static, application-owned values enter this CSP-hashable script.
export const themeScript = `(()=>{try{const s=JSON.parse(localStorage.getItem('${themeKey}'));const m=${JSON.stringify(routeThemes)};const p=location.pathname.split('/');const r=p[1]==='play'&&p[2]?m[p[2]]:undefined;const id=${JSON.stringify(ids)}.includes(s)?s:r;if(id)document.documentElement.dataset.theme=id}catch{}})()`;
