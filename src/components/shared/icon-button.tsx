import type { LucideIcon } from 'lucide-react';
import { useId, type ComponentProps } from 'react';
import { GameButton } from '@/components/shared/game-button';
import { Tooltip, TooltipTrigger, TooltipContent } from '@/components/ui/tooltip';
import { cn } from '@/lib/utils';

type Props = Omit<
  ComponentProps<typeof GameButton>,
  'children' | 'leadingIcon' | 'trailingIcon' | 'aria-label' | 'fullWidth'
> & { label: string; icon: LucideIcon; tooltip?: string; active?: boolean };

export function IconButton({
  label,
  icon: Icon,
  tooltip,
  active,
  loading,
  size = 'md',
  className,
  variant = 'ghost',
  ...props
}: Props) {
  const tooltipId = useId();
  const button = (
    <GameButton
      {...props}
      variant={active ? 'secondary' : variant}
      size={size}
      loading={loading}
      aria-label={loading ? `${label}, loading` : label}
      aria-pressed={active}
      aria-describedby={
        [props['aria-describedby'], tooltip && tooltipId].filter(Boolean).join(' ') || undefined
      }
      className={cn(
        'p-0',
        size === 'lg' ? 'size-13' : size === 'sm' ? 'size-11 sm:size-9' : 'size-11',
        className,
      )}
    >
      {!loading && <Icon aria-hidden className={size === 'sm' ? 'size-4' : 'size-5'} />}
    </GameButton>
  );
  return tooltip ? (
    <Tooltip>
      <TooltipTrigger render={button} />
      <TooltipContent id={tooltipId}>{tooltip}</TooltipContent>
    </Tooltip>
  ) : (
    button
  );
}
