import type { ComponentProps, ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { LoadingIndicator } from '@/components/shared/loading-indicator';
import { cn } from '@/lib/utils';

type Props = Omit<ComponentProps<typeof Button>, 'variant' | 'size' | 'className'> & {
  variant?: 'primary' | 'secondary' | 'outline' | 'ghost' | 'destructive';
  size?: 'sm' | 'md' | 'lg';
  leadingIcon?: ReactNode;
  trailingIcon?: ReactNode;
  loading?: boolean;
  fullWidth?: boolean;
  className?: string;
};

export function GameButton({
  variant = 'primary',
  size = 'md',
  leadingIcon,
  trailingIcon,
  loading = false,
  fullWidth,
  disabled,
  children,
  className,
  ...props
}: Props) {
  return (
    <Button
      type="button"
      {...props}
      disabled={disabled || loading}
      aria-busy={loading || undefined}
      variant={variant === 'primary' ? 'default' : variant}
      size={size === 'md' ? 'default' : size}
      className={cn(
        'h-auto max-w-full wrap-anywhere whitespace-normal duration-(--duration-fast) ease-interface enabled:active:translate-y-px motion-safe:enabled:hover:-translate-y-0.5',
        size === 'sm'
          ? 'min-h-11 px-3 sm:min-h-9'
          : size === 'lg'
            ? 'min-h-13 px-6 text-base'
            : 'min-h-11 px-4',
        variant === 'primary' && 'enabled:hover:shadow-glow',
        variant === 'outline' && 'border-input dark:border-input dark:bg-transparent',
        fullWidth && 'w-full',
        loading
          ? 'disabled:opacity-100'
          : 'disabled:bg-surface-elevated disabled:text-muted-foreground disabled:opacity-100',
        variant === 'destructive' && 'dark:bg-destructive/10 dark:hover:bg-destructive/15',
        className,
      )}
    >
      {loading ? <LoadingIndicator size="sm" decorative /> : leadingIcon}
      {children}
      {loading ? (
        <span role="status" className="sr-only">
          Loading
        </span>
      ) : (
        trailingIcon
      )}
    </Button>
  );
}
