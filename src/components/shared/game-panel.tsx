import { cva, type VariantProps } from 'class-variance-authority';
import type { ReactNode, ComponentProps } from 'react';
import { cn } from '@/lib/utils';

const panel = cva('min-w-0 rounded-xl border bg-panel wrap-anywhere', {
  variants: {
    variant: {
      default: '',
      elevated: 'bg-surface-elevated shadow-md',
      outlined: 'border-input bg-transparent',
      highlighted: 'border-panel-border shadow-glow',
      hud: 'relative rounded-panel border-panel-border before:pointer-events-none before:absolute before:-top-px before:-left-px before:size-4 before:border-t-2 before:border-l-2 before:border-highlight after:pointer-events-none after:absolute after:-right-px after:-bottom-px after:size-4 after:border-r-2 after:border-b-2 after:border-highlight',
    },
    padding: { none: 'p-0', sm: 'p-4', md: 'p-component', lg: 'p-5 sm:p-8' },
  },
  defaultVariants: { variant: 'default', padding: 'md' },
});

type Props = ComponentProps<'div'> &
  VariantProps<typeof panel> & {
    header?: ReactNode;
    description?: string;
    footer?: ReactNode;
  };

export function GamePanel({
  header,
  title,
  description,
  children,
  footer,
  variant,
  padding,
  className,
  ...props
}: Props) {
  return (
    <div {...props} className={cn(panel({ variant, padding }), className)}>
      {(header || title || description) && (
        <div className="mb-4 space-y-1">
          {header}
          {title && <h3 className="type-h3">{title}</h3>}
          {description && <p className="type-body-sm text-muted-foreground">{description}</p>}
        </div>
      )}
      {children}
      {footer && <div className="mt-4 border-t pt-4">{footer}</div>}
    </div>
  );
}
