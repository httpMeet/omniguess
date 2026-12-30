import { Progress, ProgressLabel } from '@/components/ui/progress';
import { cn } from '@/lib/utils';

type Props = {
  value: number;
  max?: number;
  label?: string;
  showPercentage?: boolean;
  segmented?: boolean;
  className?: string;
};
export function GameProgress({
  value,
  max = 100,
  label,
  showPercentage = true,
  segmented = false,
  className,
}: Props) {
  const valid = Number.isFinite(max) && max > 0;
  const limit = valid ? max : 100;
  const current = valid && Number.isFinite(value) ? Math.min(limit, Math.max(value, 0)) : 0;
  const percentage = Math.round((current / limit) * 100);
  return (
    <Progress
      value={current}
      max={limit}
      aria-label={label ? undefined : 'Progress'}
      aria-valuetext={percentage + '%'}
      className={cn(
        'min-w-0 items-center gap-2 wrap-anywhere',
        segmented &&
          '[&_[data-slot=progress-track]]:rounded-panel [&_[data-slot=progress-track]]:[mask-image:repeating-linear-gradient(to_right,black_0_calc(10%_-_3px),transparent_calc(10%_-_3px)_10%)]',
        className,
      )}
    >
      {label && <ProgressLabel>{label}</ProgressLabel>}
      {showPercentage && (
        <span aria-hidden className="ml-auto font-mono text-sm text-highlight">
          {percentage}%
        </span>
      )}
    </Progress>
  );
}
