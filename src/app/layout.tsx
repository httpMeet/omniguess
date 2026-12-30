import { AppShell } from '@/components/layout/app-shell';
import { site } from '@/config/site';
import type { Metadata } from 'next';
import { Geist, Geist_Mono, Orbitron, Space_Grotesk } from 'next/font/google';
import { ThemeProvider } from '@/components/providers/theme-provider';
import { themeScript } from '@/config/themes';
import './globals.css';

const orbitron = Orbitron({ variable: '--font-orbitron', subsets: ['latin'], weight: '700' });
const space = Space_Grotesk({
  variable: '--font-space',
  subsets: ['latin'],
  weight: '600',
  preload: false,
});

const geistSans = Geist({
  variable: '--font-geist-sans',
  subsets: ['latin'],
});

const geistMono = Geist_Mono({
  variable: '--font-geist-mono',
  subsets: ['latin'],
});

export const metadata: Metadata = site.metadata;

export default function RootLayout({ children }: LayoutProps<'/'>) {
  return (
    <html
      lang={site.language}
      data-theme="default"
      suppressHydrationWarning
      className={`${geistSans.variable} ${geistMono.variable} ${orbitron.variable} ${space.variable} dark h-full antialiased`}
    >
      {/* Only the html theme attribute changes before hydration. */}
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeScript }} />
      </head>
      <body className="flex min-h-full flex-col">
        <ThemeProvider>
          <AppShell>{children}</AppShell>
        </ThemeProvider>
      </body>
    </html>
  );
}
