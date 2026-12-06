/**
 * Shared helpers for resolving user display names and initials without ever
 * deriving usernames from email addresses (`email.split("@")[0]`), raw emails,
 * or UUID strings.
 */

export interface DisplayIdentity {
  displayName?: string | null;
  name?: string | null;
}

const UUID_LIKE_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function normalizeCandidate(value?: string | null): string {
  const trimmed = typeof value === "string" ? value.trim() : "";
  if (!trimmed) return "";
  if (trimmed.includes("@")) return "";
  if (UUID_LIKE_PATTERN.test(trimmed)) return "";
  return trimmed;
}

/**
 * Resolves a safe display name prioritizing profile `displayName`, then auth
 * `name`, and finally the localized `fallback` string. Never returns an email
 * local-part or raw email.
 */
export function resolveUserDisplayName(
  identity: DisplayIdentity | null | undefined,
  fallback = ""
): string {
  if (!identity) return fallback;
  const fromProfile = normalizeCandidate(identity.displayName);
  if (fromProfile) return fromProfile;
  const fromAuth = normalizeCandidate(identity.name);
  if (fromAuth) return fromAuth;
  return fallback;
}

/**
 * Resolves a short given/first name from the resolved display name for greetings.
 */
export function resolveFirstName(
  identity: DisplayIdentity | null | undefined,
  fallback = ""
): string {
  const full = resolveUserDisplayName(identity);
  if (!full) return fallback;
  const parts = full.split(/\s+/).filter(Boolean);
  return parts[parts.length - 1] || fallback;
}

/**
 * Derives 1-2 uppercase initials from the resolved display name, falling back
 * cleanly when no display name is available.
 */
export function getDisplayInitials(
  identity: DisplayIdentity | null | undefined,
  fallback = "TS"
): string {
  const full = resolveUserDisplayName(identity);
  if (!full) return fallback;
  const parts = full.split(/\s+/).filter(Boolean);
  if (parts.length >= 2) {
    return `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
  }
  return full.slice(0, 2).toUpperCase();
}
