// Session-expiry predicate, shared by the Worker's read paths (defense in depth,
// so expiry no longer depends on the Durable Object alarm having already run).
// Modelled and proved in verification/ExpiryContract.lean (`isExpired`,
// `servesContentFixed`, `fixed_safe`).

/**
 * True when a session is past its expiry and not kept forever.
 * @param {{ kept?: boolean, expiresAt: string | null }} meta
 * @param {number} now epoch ms (injectable for tests)
 */
export function isSessionExpired(meta, now = Date.now()) {
  return !meta.kept && !!meta.expiresAt && now >= Date.parse(meta.expiresAt);
}
