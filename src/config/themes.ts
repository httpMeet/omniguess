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

// Only static, application-owned values enter this CSP-hashable script.
export const themeScript = `(()=>{try{const id=JSON.parse(localStorage.getItem('${themeKey}'));if(${JSON.stringify(ids)}.includes(id))document.documentElement.dataset.theme=id}catch{}})()`;
