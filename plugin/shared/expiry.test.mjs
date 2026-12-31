import { test } from "node:test";
import assert from "node:assert/strict";
import { isSessionExpired } from "./expiry.mjs";

const T0 = Date.parse("2025-01-01T00:00:00.000Z");
const expiresAt = new Date(T0 + 3_600_000).toISOString(); // +1h

test("not expired before expiresAt", () => {
  assert.equal(isSessionExpired({ kept: false, expiresAt }, T0), false);
});

test("expired at/after expiresAt — the read-time guard the alarm used to be the only enforcer of", () => {
  assert.equal(isSessionExpired({ kept: false, expiresAt }, T0 + 3_600_000), true);
  assert.equal(isSessionExpired({ kept: false, expiresAt }, T0 + 7_200_000), true);
});

test("kept sessions never expire", () => {
  assert.equal(isSessionExpired({ kept: true, expiresAt }, T0 + 10 ** 12), false);
  assert.equal(isSessionExpired({ kept: true, expiresAt: null }, T0 + 10 ** 12), false);
});

test("sessions without an expiry never expire", () => {
  assert.equal(isSessionExpired({ kept: false, expiresAt: null }, T0 + 10 ** 12), false);
});
