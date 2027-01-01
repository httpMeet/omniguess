import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {
  MANAGED_ENV_KEYS,
  detectConflictingOverrides,
  validateServerEnvObject,
} from '../src/config/supabase-env-core.mjs';
import { validateGuestSecrets } from '../src/features/guest/server/guest-token-core.mjs';

const DEV_ENV_PATH = path.resolve(process.cwd(), '.env.development.local');
const SENSITIVE_ENV_FILES = ['.env.local', '.env.development.local', '.env.production.local'];

function parseEnvFile(filePath) {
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

function checkGitIgnoreProtection() {
  try {
    for (const file of SENSITIVE_ENV_FILES) {
      execFileSync('git', ['check-ignore', '-q', file], { stdio: 'ignore' });
    }
    const tracked = execFileSync('git', ['ls-files', '.env*'], { encoding: 'utf8' })
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l && l !== '.env.example');
    return tracked.length === 0;
  } catch {
    return false;
  }
}

function main() {
  const gitIgnored = checkGitIgnoreProtection();
  const fileEnv = parseEnvFile(DEV_ENV_PATH);
  if (!fileEnv) {
    console.error(
      'Configuration validation: Failed (.env.development.local missing; run `npm run env:local`)',
    );
    process.exit(1);
  }

  const missing = MANAGED_ENV_KEYS.filter((k) => !fileEnv.has(k) || !fileEnv.get(k));
  const conflicts = detectConflictingOverrides(fileEnv, process.env);
  const envObj = Object.fromEntries(fileEnv.entries());
  const validation = validateServerEnvObject(envObj, { nodeEnv: 'development' });
  const guestValidation = validateGuestSecrets(
    fileEnv.get('GUEST_COOKIE_SECRET'),
    fileEnv.get('GUEST_COOKIE_PREVIOUS_SECRET'),
  );
  const isLocalTarget = fileEnv.get('SUPABASE_TARGET') === 'local';

  const ok =
    missing.length === 0 &&
    conflicts.length === 0 &&
    validation.ok &&
    guestValidation.ok &&
    isLocalTarget &&
    gitIgnored;

  console.log('Diagnostic mode: Offline configuration validation (live stack not queried)');
  console.log(`Supabase target: ${isLocalTarget ? 'Local' : 'Invalid'}`);
  console.log(
    `Managed variables: ${missing.length === 0 ? 'All present' : `Missing (${missing.join(', ')})`}`,
  );
  console.log(
    `Process env overrides: ${conflicts.length === 0 ? 'None conflicting' : `Conflict (${conflicts.join(', ')})`}`,
  );
  console.log(`Validation result: ${validation.ok ? 'Passed' : `Failed (${validation.error})`}`);
  console.log(
    `Guest cookie secret: ${guestValidation.ok ? 'Passed' : `Failed (${guestValidation.error})`}`,
  );
  console.log(`Git ignore protection: ${gitIgnored ? 'Passed' : 'Failed'}`);
  console.log(`Configuration validation: ${ok ? 'Passed' : 'Failed'}`);

  if (!ok) {
    process.exit(1);
  }
}

main();
