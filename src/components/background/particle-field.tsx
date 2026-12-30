'use client';

import { useEffect, useRef } from 'react';
import { motionIsReduced } from '@/hooks/use-visual-preferences';
import { useTheme } from '@/hooks/use-theme';

export function ParticleField() {
  const ref = useRef<HTMLCanvasElement>(null);
  const { activeTheme } = useTheme();
  useEffect(() => {
    const canvas = ref.current;
    const ctx = canvas?.getContext('2d');
    if (!canvas || !ctx || motionIsReduced()) return;
    const color = getComputedStyle(canvas).color;
    const points = Array.from({ length: 45 }, () => ({
      x: Math.random(),
      y: Math.random(),
      depth: Math.random(),
      phase: Math.random() * Math.PI * 2,
    }));
    let width = 0,
      height = 0,
      count = 0,
      frame = 0,
      last = 0;
    function resize() {
      if (!canvas || !ctx) return;
      const ratio = Math.min(window.devicePixelRatio, 1.5);
      width = canvas.clientWidth;
      height = canvas.clientHeight;
      count = width < 640 ? 12 : width < 1024 ? 25 : 45;
      canvas.width = Math.round(width * ratio);
      canvas.height = Math.round(height * ratio);
      ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
      ctx.fillStyle = color;
    }
    function draw(time: number) {
      if (!ctx || document.hidden) return;
      frame = requestAnimationFrame(draw);
      if (time - last < 1000 / 30) return;
      const dt = last ? Math.min((time - last) / 1000, 0.1) : 0;
      last = time;
      ctx.clearRect(0, 0, width, height);
      for (let i = 0; i < count; i++) {
        const point = points[i];
        point.phase += dt * (0.35 + point.depth * 0.35);
        point.x = (point.x + dt * 0.003 * Math.cos(point.phase) + 1) % 1;
        point.y = (point.y - dt * (0.004 + point.depth * 0.009) + 1) % 1;
        const radius = 0.65 + point.depth;
        const x = point.x * width,
          y = point.y * height;
        const alpha = 0.28 + 0.24 * point.depth + 0.12 * Math.sin(point.phase);
        ctx.globalAlpha = alpha * 0.14;
        ctx.beginPath();
        ctx.arc(x, y, radius * 3, 0, Math.PI * 2);
        ctx.fill();
        ctx.globalAlpha = alpha;
        ctx.beginPath();
        ctx.arc(x, y, radius, 0, Math.PI * 2);
        ctx.fill();
      }
    }
    function sync() {
      cancelAnimationFrame(frame);
      last = 0;
      if (!document.hidden) frame = requestAnimationFrame(draw);
    }
    resize();
    const observer = new ResizeObserver(resize);
    observer.observe(canvas);
    document.addEventListener('visibilitychange', sync);
    sync();
    return () => {
      cancelAnimationFrame(frame);
      observer.disconnect();
      document.removeEventListener('visibilitychange', sync);
    };
  }, [activeTheme]);
  return <canvas ref={ref} className="absolute inset-0 size-full text-particle" />;
}
