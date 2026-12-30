import {
  CheckCircle2,
  Circle,
  TriangleAlert,
  Info,
  CircleX,
  LockKeyhole,
  CheckCheck,
  CircleDashed,
  X,
  CircleHelp,
  ArrowUp,
  ArrowDown,
} from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { cn } from '@/lib/utils';

const statuses = {
  default: [Circle, 'Default', 'text-foreground'],
  success: [CheckCircle2, 'Success', 'text-success'],
  warning: [TriangleAlert, 'Warning', 'text-warning'],
  information: [Info, 'Information', 'text-information'],
  destructive: [CircleX, 'Error', 'text-destructive'],
  locked: [LockKeyhole, 'Locked', 'text-muted-foreground'],
  exact: [CheckCheck, 'Exact', 'text-match-exact'],
  partial: [CircleDashed, 'Partial', 'text-match-partial'],
  incorrect: [X, 'Incorrect', 'text-match-incorrect'],
  unknown: [CircleHelp, 'Unknown', 'text-attribute-unknown'],
  higher: [ArrowUp, 'Higher', 'text-attribute-higher'],
  lower: [ArrowDown, 'Lower', 'text-attribute-lower'],
} as const;

export type StatusVariant = keyof typeof statuses;
export function StatusBadge({
  variant = 'default',
  children,
  className,
}: {
  variant?: StatusVariant;
  children?: string;
  className?: string;
}) {
  const [Icon, label, color] = statuses[variant];
  return (
    <Badge
      variant="outline"
      className={cn(
        'h-auto max-w-full gap-1.5 border-current/30 bg-background-elevated px-2.5 py-1 wrap-anywhere whitespace-normal',
        color,
        className,
      )}
    >
      <Icon aria-hidden className="shrink-0" />
      {children ?? label}
    </Badge>
  );
}
