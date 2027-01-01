import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {
  MANAGED_ENV_KEYS,
  OPTIONAL_MANAGED_ENV_KEYS,
  detectConflictingOverrides,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';
import { validateGuestSecrets } from '../src/features/guest/server/guest-token-core.mjs';

const DEV_ENV_PATH = path.resolve(process.cwd(), '.env.development.local');
const BUILD_ID_PATH = path.resolve(process.cwd(), '.next', 'BUILD_ID');
const BUILD_META_PATH = path.resolve(process.cwd(), '.next', 'omniguess-build-target.json');

function clearBuildMeta() {
  if (fs.existsSync(BUILD_META_PATH)) {
    fs.unlinkSync(BUILD_META_PATH);
  }
}

function writeLocalBuildMeta() {
  if (!fs.existsSync(BUILD_ID_PATH)) return;
  const buildId = fs.readFileSync(BUILD_ID_PATH, 'utf8').trim();
  if (!buildId) return;
  fs.writeFileSync(
    BUILD_META_PATH,
    `${JSON.stringify({ target: 'local', buildId }, null, 2)}\n`,
    'utf8',
  );
}

function verifyLocalBuildMeta() {
  if (!fs.existsSync(BUILD_ID_PATH) || !fs.existsSync(BUILD_META_PATH)) {
    console.error(
      'Missing local build identification metadata. Run `npm run build:local` before `npm run start:local`.',
    );
    process.exit(1);
  }
  const actualBuildId = fs.readFileSync(BUILD_ID_PATH, 'utf8').trim();
  let meta;
  try {
    meta = JSON.parse(fs.readFileSync(BUILD_META_PATH, 'utf8'));
  } catch {
    console.error('Corrupt build identification metadata. Run `npm run build:local`.');
    process.exit(1);
  }
  if (meta?.target !== 'local' || meta?.buildId !== actualBuildId) {
    console.error(
      'Existing .next build is not a matching local build (hosted, unidentified, or stale). Run `npm run build:local`.',
    );
    process.exit(1);
  }
}

function loadEnvMap(filePath) {
  if (!fs.existsSync(filePath)) return null;
  const map = new Map();
  for (const line of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq === -1) continue;
    map.set(trimmed.slice(0, eq).trim(), trimmed.slice(eq + 1).trim());
  }
  return map;
}

function main() {
  const args = process.argv.slice(2);
  if (args.length === 0) {
    console.error('Usage: node scripts/with-local-env.mjs <command> [args...]');
    process.exit(1);
  }

  const fileEnv = loadEnvMap(DEV_ENV_PATH);
  if (!fileEnv) {
    console.error(
      'Missing .env.development.local. Run `npm run env:local` with local Supabase running.',
    );
    process.exit(1);
  }

  for (const key of MANAGED_ENV_KEYS) {
    if (!fileEnv.has(key) || !fileEnv.get(key)) {
      console.error(`Missing required local variable ${key} in .env.development.local.`);
      process.exit(1);
    }
  }

  const conflicts = detectConflictingOverrides(fileEnv, process.env);
  if (conflicts.length > 0) {
    console.error(
      `Conflicting process environment override(s) detected for: ${conflicts.join(', ')}. Unset them before running local commands.`,
    );
    process.exit(1);
  }

  const envObj = Object.fromEntries(fileEnv.entries());
  const validation = validateServerEnvObject(envObj, { nodeEnv: process.env.NODE_ENV });
  if (!validation.ok) {
    console.error(`Local environment validation failed: ${validation.error}`);
    process.exit(1);
  }

  if (validation.value.target !== 'local') {
    console.error('Refusing to run local wrapper with non-local SUPABASE_TARGET.');
    process.exit(1);
  }

  const guestValidation = validateGuestSecrets(
    fileEnv.get('GUEST_COOKIE_SECRET'),
    fileEnv.get('GUEST_COOKIE_PREVIOUS_SECRET'),
  );
  if (!guestValidation.ok) {
    console.error(`Local guest secret validation failed: ${guestValidation.error}`);
    process.exit(1);
  }

  const childEnv = { ...process.env };
  for (const key of MANAGED_ENV_KEYS) {
    childEnv[key] = fileEnv.get(key);
  }
  for (const key of OPTIONAL_MANAGED_ENV_KEYS) {
    const val = fileEnv.get(key);
    // Explicitly inject empty string when absent locally so lower-priority .env.local
    // cannot populate it during Next.js environment loading.
    childEnv[key] = val ? val : '';
  }

  const isBuildCmd = args.includes('build');
  const isStartCmd = args.includes('start');

  if (isStartCmd) {
    verifyLocalBuildMeta();
  }
  if (isBuildCmd) {
    // Invalidate stale marker BEFORE starting build so a failed build never leaves a misleading marker.
    clearBuildMeta();
  }

  const child = spawn(args[0], args.slice(1), {
    stdio: 'inherit',
    env: childEnv,
    shell: false,
  });

  const forward = (signal) => {
    if (!child.killed) {
      child.kill(signal);
    }
  };
  process.on('SIGINT', () => forward('SIGINT'));
  process.on('SIGTERM', () => forward('SIGTERM'));

  child.on('exit', (code, signal) => {
    if (signal) {
      process.kill(process.pid, signal);
    } else {
      if (isBuildCmd && code === 0) {
        writeLocalBuildMeta();
      }
      process.exit(code ?? 1);
    }
  });
}

main();
