import { LoaderCircle } from 'lucide-react';
import { cn } from '@/lib/utils';

type Props = {
  size?: 'sm' | 'md';
  label?: string;
  showText?: boolean;
  decorative?: boolean;
  className?: string;
};

export function LoadingIndicator({
  size = 'md',
  label = 'Loading',
  showText = false,
  decorative = false,
  className,
}: Props) {
  return (
    <span
      role={decorative ? undefined : 'status'}
      aria-hidden={decorative || undefined}
      className={cn('inline-flex items-center gap-2 text-sm', className)}
    >
      <LoaderCircle
        aria-hidden
        className={cn('motion-safe:animate-spin', size === 'sm' ? 'size-4' : 'size-6')}
      />
      {!decorative && <span className={showText ? 'wrap-anywhere' : 'sr-only'}>{label}</span>}
    </span>
  );
}
