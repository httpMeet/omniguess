import Link from 'next/link';
import { GamePanel } from '@/components/shared/game-panel';
import { GameProgress } from '@/components/shared/game-progress';
import ShellControls from './shell-controls';

export default function ShellPreview() {
  return (
    <main className="mx-auto w-full max-w-content px-page py-6">
      <p className="type-label text-highlight">Development / Shell</p>
      <h1 className="mt-3 type-h1">Interface preview</h1>
      <p className="mt-3 max-w-prose text-muted-foreground">
        Switch themes or open settings in the floating bar. Scroll to check that controls and
        keyboard focus stay visible.
      </p>
      <ShellControls />
      <h2 className="mt-section mb-5 type-h2">Scroll test</h2>
      <div className="space-y-6">
        {Array.from({ length: 6 }, (_, index) => (
          <GamePanel
            key={index}
            padding="lg"
            variant={index % 2 ? 'default' : 'outlined'}
            title={'Sample panel 0' + (index + 1)}
            footer={
              <a
                className="inline-flex min-h-11 items-center text-highlight underline"
                href="#page-content"
              >
                Return to top
              </a>
            }
          >
            <GameProgress
              label="Example reading"
              value={30 + index * 10}
              segmented={index % 2 === 0}
            />
          </GamePanel>
        ))}
      </div>
      <div className="my-8 flex flex-wrap gap-6 text-highlight underline">
        <Link href="/dev/themes">Theme studio</Link>
        <Link href="/dev/components">Component library</Link>
      </div>
    </main>
  );
}
