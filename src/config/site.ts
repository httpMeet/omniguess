import type { Metadata } from 'next';
import { version } from '../../package.json';

const name = 'OmniGuess';
const description =
  'An alien guessing game where you identify a mystery alien from clues about its traits and home planet.';
const url = new URL(process.env.NEXT_PUBLIC_APP_URL || 'http://localhost:3000');

export const site = {
  name,
  description,
  version,
  url,
  language: 'en',
  metadata: {
    metadataBase: url,
    applicationName: name,
    icons: { icon: '/images/icons/omniguess.svg' },
    title: { default: name, template: `%s | ${name}` },
    description,
  } satisfies Metadata,
};
