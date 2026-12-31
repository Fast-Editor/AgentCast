# Lean verification (MVP)

A small, self-contained [Lean 4](https://lean-lang.org/) model of one
safety-critical invariant in AgentCast, plus a machine-checked finding about how
`main` currently enforces it.

It is an MVP of a larger idea: keep an executable Lean model of the server's
observable contracts, **prove** the invariants that must hold, and use the same
model to **catch where the implementation diverges** from them.

## The invariant

A shared session link must stop being viewable once it expires. The contract:

> After a session has expired (`now ≥ expiresAt`, and it is not `kept`), no read
> path returns its content.

## What Lean checks ([`ExpiryContract.lean`](./ExpiryContract.lean))

| Result | Lean name | Meaning |
| --- | --- | --- |
| **Finding (machine-checked)** | `expiry_can_leak` | A state reachable in one clock tick where the session is **expired** yet the **current** read path still serves it. |
| **Proved (model)** | `fixed_safe` | A read path that checks expiry at read time **never** serves an expired session — in *every* state, with no dependence on the alarm. |
| **Proved (model)** | `fixed_refuses_expired` | Equivalently, an expired session is always refused by the fixed read. |

### The finding

In `plugin/server/src/session.ts`, expiry is enforced **only** by the Durable
Object `alarm()` (L440 → `wipe()`). The read paths — `getState` (L252), `ask`
(L263), and the WebSocket snapshot (`fetch` / `sendSnapshot`, L351 / L739) — do
**not** compare `expiresAt` to the current time; neither do `meta()`,
`authorizedViewer()`, or `readEvents()`.

So "expired ⇒ not viewable" is a *safety* property propped up by a *liveness*
mechanism: in the window after `expiresAt` but before the alarm fires and wipes,
every read serves the full session. `expiry_can_leak` exhibits exactly that
state; `fixed_safe` shows a read-time expiry check turns the property into a
**local invariant** that holds regardless of alarm timing (defense in depth).

### Trust base

Proofs **about the model**, not the Worker. They transfer to the implementation
insofar as the real read paths are faithfully abstracted by one `servesContent`
(verified: none of them check expiry) and `isExpired` mirrors the alarm's own
test `!kept && now ≥ expiresAt` (session.ts L440 uses a 1s grace, elided). The
model does not cover the archive/rehydrate path or clock skew between nodes.

`#print axioms` confirms no `sorry`: `expiry_can_leak` depends on **no axioms**;
`fixed_safe` only on `propext`.

## The fix

`plugin/shared/expiry.mjs` exports the pure predicate `isSessionExpired(meta, now)`
— the implementation of the Lean `servesContentFixed` guard — and the Worker read
paths (`getState`, `ask`, the WebSocket `fetch`) now return `410` when it holds,
independent of the alarm. `plugin/shared/expiry.test.mjs` (`npm test`) checks the
predicate; `fixed_safe` is the proof that this guard never serves an expired
session in any state. (Same shared-pure-module pattern as `shared/redact.mjs`.)

## Check it yourself

With [`elan`](https://github.com/leanprover/elan) installed (it reads
`lean-toolchain` and fetches Lean 4.37.1 automatically):

```bash
cd verification
lake build
```

A successful build *is* the proof. CI re-checks it on every PR touching
`verification/` ([`.github/workflows/lean-verification.yml`](../.github/workflows/lean-verification.yml)).
