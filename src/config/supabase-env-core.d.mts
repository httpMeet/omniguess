export type ValidationResult<T> = { ok: true; value: T } | { ok: false; error: string };
export type SupabaseTarget = 'local' | 'hosted';

export const EXPECTED_LOCAL_API_ORIGIN: string;
export const LOOPBACK_HOSTNAMES: ReadonlySet<string>;
export const MANAGED_ENV_KEYS: readonly string[];
export const OPTIONAL_MANAGED_ENV_KEYS: readonly string[];

export function isLoopbackUrl(value: string): boolean;
export function decodeJwtRole(value: string): {
  isJwt: boolean;
  valid: boolean;
  role: string | null;
};
export function validateSupabaseUrl(
  rawUrl: unknown,
  options?: { target?: SupabaseTarget; nodeEnv?: string },
): ValidationResult<string>;
export function validatePublishableKey(rawKey: unknown): ValidationResult<string>;
export function validateSecretKey(rawKey: unknown): ValidationResult<string>;
export function validateServerEnvObject(
  env: Record<string, string | undefined>,
  options?: { nodeEnv?: string },
): ValidationResult<{
  target: SupabaseTarget;
  url: string;
  publishableKey: string;
  secretKey: string;
}>;
export function detectConflictingOverrides(
  fileEnv: Map<string, string>,
  processEnv: Record<string, string | undefined>,
): string[];
