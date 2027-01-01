import { House, Play, Trophy, CircleHelp } from 'lucide-react';

export const navigation = [
  { name: 'Home', icon: House, href: '/' },
  { name: 'Play', icon: Play, href: '/play' },
  { name: 'Leaderboard', icon: Trophy, href: null },
  { name: 'How to Play', icon: CircleHelp, href: null },
] as const;
