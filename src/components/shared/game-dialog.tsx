import type { ReactNode, ReactElement } from 'react';
import {
  Dialog,
  DialogTrigger,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
  DialogFooter,
  DialogClose,
} from '@/components/ui/dialog';
import { GameButton } from '@/components/shared/game-button';

type Props = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  trigger?: ReactElement;
  title: string;
  description: string;
  children: ReactNode;
  primary: { label: string; onClick: () => void; loading?: boolean; disabled?: boolean };
  secondary?: { label: string; onClick?: () => void };
};

export function GameDialog({
  open,
  onOpenChange,
  trigger,
  title,
  description,
  children,
  primary,
  secondary,
}: Props) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      {trigger && <DialogTrigger render={trigger} />}
      <DialogContent className="flex max-h-[calc(100dvh-2rem)] flex-col overflow-hidden border border-panel-border wrap-anywhere sm:max-w-lg">
        <DialogHeader className="shrink-0 pr-10">
          <DialogTitle className="type-h3">{title}</DialogTitle>
          <DialogDescription>{description}</DialogDescription>
        </DialogHeader>
        <div className="min-h-0 min-w-0 flex-1 overflow-y-auto overscroll-contain pr-1">
          {children}
        </div>
        <DialogFooter className="shrink-0">
          {secondary && (
            <DialogClose
              render={
                <GameButton variant="outline" onClick={secondary.onClick}>
                  {secondary.label}
                </GameButton>
              }
            />
          )}
          <GameButton
            onClick={primary.onClick}
            loading={primary.loading}
            disabled={primary.disabled}
          >
            {primary.label}
          </GameButton>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
