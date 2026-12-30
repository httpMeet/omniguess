import { PageEntrance } from '@/components/layout/page-entrance';
import { site } from '@/config/site';

export default function Home() {
  return (
    <main className="flex flex-1 items-center justify-center p-4 pb-16 text-center">
      <PageEntrance className="flex flex-col items-center">
        <svg
          aria-hidden="true"
          viewBox="0 0 144 112"
          className="mb-5 w-28 text-primary sm:w-36"
          fill="currentColor"
        >
          <ellipse
            cx="72"
            cy="57"
            rx="67"
            ry="21"
            transform="rotate(-24 72 57)"
            stroke="currentColor"
            strokeWidth="2"
            fill="none"
          />
          <path
            fillRule="evenodd"
            stroke="var(--background)"
            strokeWidth="4"
            d="M72 12C17 12 22 73 64 99Q72 104 80 99C122 73 127 12 72 12ZM46 51Q65 54 66 72Q47 71 46 51ZM98 51Q79 54 78 72Q97 71 98 51Z"
          />
          <path d="M22 14Q23 23 32 24Q23 25 22 34Q21 25 12 24Q21 23 22 14ZM121 74Q122 81 129 82Q122 83 121 90Q120 83 113 82Q120 81 121 74Z" />
          <circle cx="124" cy="23" r="4" />
        </svg>
        <h1 className="font-display text-[clamp(1.75rem,10vw,5.5rem)] leading-none font-bold tracking-[-0.045em]">
          {site.name.slice(0, 4)}
          <span className="text-primary">{site.name.slice(4)}</span>
        </h1>
        <p className="mt-4 font-mono text-xs tracking-[0.22em] text-muted-foreground uppercase sm:text-sm">
          Alien Guessing Game
        </p>
        <p className="mt-10 flex items-center gap-2.5 rounded-full border bg-surface px-4 py-2 font-mono text-xs text-highlight">
          <span
            aria-hidden="true"
            className="size-2 rounded-full bg-primary shadow-[0_0_10px_var(--primary)]"
          />
          System Online
        </p>
      </PageEntrance>
    </main>
  );
}
