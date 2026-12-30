import { useId, type ComponentProps, type ReactNode } from 'react';
import type { LucideIcon } from 'lucide-react';
import { Input } from '@/components/ui/input';
import { LoadingIndicator } from '@/components/shared/loading-indicator';
import { cn } from '@/lib/utils';

type Props = ComponentProps<'input'> & {
  label: string;
  icon?: LucideIcon;
  action?: ReactNode;
  helper?: string;
  error?: string;
  loading?: boolean;
};

export function GameInput({
  id,
  label,
  icon: Icon,
  action,
  helper,
  error,
  loading,
  className,
  disabled,
  'aria-describedby': describedBy,
  ...props
}: Props) {
  const uid = useId();
  const field = id ?? uid;
  const ids = [describedBy, helper && field + '-help', error && field + '-error']
    .filter(Boolean)
    .join(' ');
  return (
    <div className="min-w-0 space-y-2 text-sm wrap-anywhere">
      <label htmlFor={field} className="block font-medium">
        {label}
      </label>
      <div className="relative flex items-center">
        {Icon && (
          <Icon
            aria-hidden
            className="pointer-events-none absolute left-3 size-4 text-muted-foreground"
          />
        )}
        <Input
          {...props}
          id={field}
          disabled={disabled}
          aria-busy={loading || undefined}
          aria-invalid={error ? true : props['aria-invalid']}
          aria-describedby={ids || undefined}
          className={cn(
            'h-12 bg-background disabled:text-muted-foreground disabled:opacity-100 dark:bg-background dark:disabled:bg-surface-elevated dark:aria-invalid:border-destructive',
            Icon && 'pl-10',
            (action || loading) && 'pr-13',
            className,
          )}
        />
        {loading ? (
          <LoadingIndicator size="sm" className="absolute right-4 text-highlight" />
        ) : (
          !disabled && action && <span className="absolute right-0.5">{action}</span>
        )}
      </div>
      {helper && (
        <p id={field + '-help'} className="text-muted-foreground">
          {helper}
        </p>
      )}
      {error && (
        <p id={field + '-error'} role="alert" className="text-destructive">
          {error}
        </p>
      )}
    </div>
  );
}
