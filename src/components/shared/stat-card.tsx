import { ArrowDownRight, ArrowUpRight, type LucideIcon } from 'lucide-react';
import { GamePanel } from '@/components/shared/game-panel';

type Props = {
  label: string;
  value: number | string;
  icon?: LucideIcon;
  support?: string;
  trend?: { direction: 'up' | 'down'; text: string };
  className?: string;
};
export function StatCard({ label, value, icon: Icon, support, trend, className }: Props) {
  const Arrow = trend?.direction === 'up' ? ArrowUpRight : ArrowDownRight;
  return (
    <GamePanel className={className}>
      <dl className="@container">
        <dt className="flex items-start gap-2 type-body-sm text-muted-foreground">
          {Icon && <Icon aria-hidden className="size-5 shrink-0 text-highlight" />}
          {label}
        </dt>
        <dd className="my-3 type-score text-[clamp(1.25rem,16cqw,3rem)]">{value}</dd>
      </dl>
      {trend && (
        <span className="inline-flex items-center gap-1 text-sm text-highlight">
          <Arrow size={16} aria-hidden />
          <span className="sr-only">{trend.direction}</span>
          {trend.text}
        </span>
      )}
      {support && <p className="type-caption text-muted-foreground">{support}</p>}
    </GamePanel>
  );
}
