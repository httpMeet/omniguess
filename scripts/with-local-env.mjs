import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {
  MANAGED_ENV_KEYS,
  detectConflictingOverrides,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';

const DEV_ENV_PATH = path.resolve(process.cwd(), '.env.development.local');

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

  const childEnv = { ...process.env };
  for (const key of MANAGED_ENV_KEYS) {
    childEnv[key] = fileEnv.get(key);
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
      process.exit(code ?? 1);
    }
  });
}

main();
