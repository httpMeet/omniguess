'use client';

import { useEffect, type ReactNode } from 'react';
import { useAnimate } from 'motion/react';
import { entrances, motionDuration } from '@/config/animations';
import { useVisualPreferences, motionIsReduced } from '@/hooks/use-visual-preferences';

export function PageEntrance({
  children,
  className,
  preset = 'fadeUp',
}: {
  children: ReactNode;
  className?: string;
  preset?: keyof typeof entrances;
}) {
  const [scope, animate] = useAnimate<HTMLDivElement>();
  const { reduced } = useVisualPreferences();
  useEffect(() => {
    if (reduced || motionIsReduced()) return;
    const start = entrances[preset];
    const animation = animate(
      scope.current,
      {
        opacity: [start.opacity, 1],
        y: ['y' in start ? start.y : 0, 0],
        scale: ['scale' in start ? start.scale : 1, 1],
      },
      { duration: motionDuration(preset === 'menu' ? 'fast' : 'normal'), ease: 'easeOut' },
    );
    return () => animation.complete();
  }, [animate, scope, preset, reduced]);
  return (
    <div ref={scope} className={className}>
      {children}
    </div>
  );
}
