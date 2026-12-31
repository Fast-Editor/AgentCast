/-
  Keel — a Lean 4 model of AgentCast's session-expiry safety contract.

  AgentCast shares a live, link-viewable session that must stop being viewable
  once it expires (plugin/server/src/session.ts). Expiry is currently enforced
  ONLY by the Durable Object `alarm()` (session.ts L440), which calls `wipe()`.
  None of the read paths — `getState` (L252), `ask` (L263), or the WebSocket
  snapshot (`fetch` / `sendSnapshot`, L351 / L739) — compare `expiresAt` to the
  current time; `meta()`, `authorizedViewer()` and `readEvents()` don't either.

  So the safety property "expired ⇒ not viewable" holds only while the alarm is
  timely: in the window after `expiresAt` but before the alarm fires and wipes,
  every read serves the full session. This file models that, machine-checks the
  gap, and proves that a read-time expiry check closes it — turning a property
  that depends on alarm *liveness* into a local *safety* invariant.

  Trust base: the real read paths are abstracted as one `servesContent`;
  `isExpired` mirrors the alarm's own test `!kept && now ≥ expiresAt`
  (session.ts L440 uses a 1s grace, elided here).

  Checked with Lean 4.37.1, no Mathlib.
-/
namespace AgentCast

abbrev Time := Nat

structure St where
  expiresAt : Option Time   -- none ⇔ kept / no expiry
  kept      : Bool
  wiped     : Bool          -- the alarm has run wipe()
  now       : Time
deriving DecidableEq

/-- `!kept && now ≥ expiresAt` — the alarm's own expiry test (session.ts L440). -/
def isExpired (s : St) : Bool :=
  !s.kept && (match s.expiresAt with
              | some e => decide (s.now ≥ e)
              | none   => false)

/-- CURRENT read paths: content is served as long as the alarm hasn't wiped it. -/
def servesContentNow (s : St) : Bool := !s.wiped

/-- FIXED read paths: also refuse an expired session (defense in depth). -/
def servesContentFixed (s : St) : Bool := !s.wiped && !isExpired s

/-- One step of the world the Durable Object lives in. -/
inductive Step : St → St → Prop
  | tick  (s : St) (d : Time) : Step s { s with now := s.now + d }
  | alarm (s : St)            : Step s { s with wiped := s.wiped || isExpired s }
  | keep  (s : St)            : Step s { s with kept := true, expiresAt := none }

/-! ### The contract, proved for the fixed read path. -/

/-- The fixed read never serves an expired session — a LOCAL fact, true in
    every state, with no dependence on whether the alarm has run. -/
theorem fixed_safe (s : St) : servesContentFixed s = true → isExpired s = false := by
  unfold servesContentFixed
  cases h : isExpired s <;> simp_all

/-- Equivalently: an expired session is always refused by the fixed read. -/
theorem fixed_refuses_expired (s : St) (h : isExpired s = true) :
    servesContentFixed s = false := by
  unfold servesContentFixed; simp [h]

/-! ### The gap in the current code (machine-checked). -/

/-- A session created with a 100-tick TTL. -/
def created : St := { expiresAt := some 100, kept := false, wiped := false, now := 0 }

/-- Reachable in a single `tick`: the clock passes expiry, the alarm has not
    fired, so the session is expired yet the CURRENT read path still serves it. -/
theorem expiry_can_leak :
    ∃ s0 s1, Step s0 s1 ∧ isExpired s1 = true ∧ servesContentNow s1 = true :=
  ⟨created, { created with now := created.now + 150 },
   Step.tick created 150, by decide, by decide⟩

-- Provenance: no `sorry` / extra axioms.
#print axioms fixed_safe
#print axioms fixed_refuses_expired
#print axioms expiry_can_leak

end AgentCast
