import { Lightbulb, type LucideIcon } from 'lucide-react';
import { GamePanel } from '@/components/shared/game-panel';
import { GameButton } from '@/components/shared/game-button';
import { StatusBadge } from '@/components/shared/status-badge';

type Props = { title: string; icon?: LucideIcon; disabled?: boolean } & (
  | { state: 'locked'; requirement: string; text?: never }
  | { state: 'available'; onReveal: () => void; text?: never }
  | { state: 'revealed'; text: string }
);
export function HintCard(props: Props) {
  const { icon: Icon = Lightbulb, state, title } = props;
  return (
    <GamePanel
      title={title}
      header={
        <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
          <Icon aria-hidden className="size-5 text-highlight" />
          <StatusBadge
            variant={
              state === 'locked' ? 'locked' : state === 'available' ? 'information' : 'success'
            }
          >
            {state === 'locked' ? 'Locked' : state === 'available' ? 'Available' : 'Revealed'}
          </StatusBadge>
        </div>
      }
    >
      {props.state === 'available' ? (
        <GameButton size="sm" variant="outline" disabled={props.disabled} onClick={props.onReveal}>
          Reveal hint
        </GameButton>
      ) : (
        <p className="text-sm text-muted-foreground">
          {props.state === 'locked' ? props.requirement : props.text}
        </p>
      )}
    </GamePanel>
  );
}
