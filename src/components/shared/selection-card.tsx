import { CheckCircle2, LockKeyhole, type LucideIcon } from 'lucide-react';
import type { ComponentProps, ReactNode } from 'react';
import { cn } from '@/lib/utils';

type Props = Omit<ComponentProps<'button'>, 'children' | 'title'> & {
  title: string;
  description: string;
  icon?: LucideIcon;
  image?: ReactNode;
  badge?: ReactNode;
  meta?: ReactNode;
  indicator?: ReactNode;
  selected?: boolean;
  locked?: boolean;
  contentClassName?: string;
};

export function SelectionCard({
  title,
  description,
  icon: Icon,
  image,
  badge,
  meta,
  indicator,
  selected = false,
  locked,
  disabled,
  className,
  contentClassName,
  ...props
}: Props) {
  const showHeaderRow = Boolean(Icon || badge || locked || (selected && !indicator));
  return (
    <button
      type="button"
      {...props}
      disabled={disabled || locked}
      aria-pressed={selected}
      className={cn(
        'flex w-full min-w-0 flex-col gap-3 rounded-xl border border-input bg-surface p-4 text-left wrap-anywhere transition-colors enabled:hover:border-ring enabled:hover:bg-surface-elevated disabled:cursor-not-allowed disabled:text-muted-foreground aria-pressed:border-ring aria-pressed:bg-surface-elevated',
        className,
      )}
    >
      {image}
      <span className={cn('flex min-w-0 flex-1 flex-col gap-3', contentClassName)}>
        {showHeaderRow && (
          <span className="flex w-full flex-wrap items-center gap-2">
            {Icon && <Icon aria-hidden className="size-6 text-highlight" />}
            {badge}
            {locked ? (
              <span className="ml-auto flex items-center gap-1 text-xs">
                <LockKeyhole aria-hidden size={15} />
                Locked
              </span>
            ) : (
              selected &&
              !indicator && <CheckCircle2 aria-hidden className="ml-auto size-5 text-highlight" />
            )}
          </span>
        )}
        <span className="type-h3">{title}</span>
        <span className="type-body-sm text-muted-foreground">{description}</span>
        {meta}
      </span>
      {indicator}
    </button>
  );
}
