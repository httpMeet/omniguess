'use client';

import { useEffect, useRef, type ReactNode } from 'react';
import { motion } from 'motion/react';
import { interactions } from '@/config/animations';
import styles from './home.module.css';

type Props = { children: ReactNode; onPlay: () => void; activating: boolean; reduced: boolean };

export function InteractiveDial({ children, onPlay, activating, reduced }: Props) {
  const dial = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    function sync() {
      dial.current?.toggleAttribute('data-paused', document.hidden);
    }
    sync();
    document.addEventListener('visibilitychange', sync);
    return () => document.removeEventListener('visibilitychange', sync);
  }, []);
  return (
    <div className={styles.instrument}>
      <motion.button
        ref={dial}
        type="button"
        aria-label="Activate dial to play"
        className={styles.dial}
        disabled={activating}
        onClick={onPlay}
        data-activating={activating || undefined}
        whileHover={reduced || activating ? undefined : { scale: 1.028 }}
        whileTap={reduced ? undefined : interactions.press}
        animate={{ scale: activating && !reduced ? 0.96 : 1 }}
        transition={{ type: 'spring', stiffness: 330, damping: 26 }}
      >
        {children}
      </motion.button>
    </div>
  );
}
