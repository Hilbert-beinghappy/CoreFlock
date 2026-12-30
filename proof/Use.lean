import Ledger

namespace Use

structure Scope where
  slot : Nat
  owner : Nat
  revision : Nat
  now : Nat
  deriving DecidableEq, Repr

structure Evidence where
  slot : Nat
  owner : Nat
  gen : Nat
  revision : Nat
  used : Nat
  deadline : Nat
  grant : Nat
  holder : Nat
  deriving DecidableEq, Repr

def live (s : Ledger.Slot) : Prop := s.phase = 2 ∨ s.phase = 3

def bound (s : Ledger.Slot) (c : Scope) (e : Evidence) : Prop :=
  c.slot < 2 ∧ 0 < c.owner ∧ 0 < c.revision ∧
  e.slot = c.slot ∧ e.owner = c.owner ∧ e.gen = s.gen ∧ e.revision = c.revision

def known (s : Ledger.Slot) (e : Evidence) : Prop :=
  e.used = s.used ∧ e.grant ≤ 1 ∧ e.holder ≤ 2

def needed (c : Scope) (e : Evidence) : Prop :=
  e.grant = 1 ∧ e.holder = 1 ∧ c.now < e.deadline

instance (s : Ledger.Slot) : Decidable (live s) := by
  unfold live
  infer_instance

instance (s : Ledger.Slot) (c : Scope) (e : Evidence) : Decidable (bound s c e) := by
  unfold bound
  infer_instance

instance (s : Ledger.Slot) (e : Evidence) : Decidable (known s e) := by
  unfold known
  infer_instance

instance (c : Scope) (e : Evidence) : Decidable (needed c e) := by
  unfold needed
  infer_instance

/-- Only 6 and 7 are Ledger events. A stale observation cannot renew a use. -/
def verdict (s : Ledger.Slot) (c : Scope) (e : Evidence) : Nat :=
  if live s ∧ bound s c e then
    if known s e then if needed c e then 1 else 6
    else 7
  else 0

def issue (s : Ledger.Slot) (code : Nat) : Ledger.Slot :=
  if code = 6 ∨ code = 7 then Ledger.step s ⟨code, s.gen, s.seq, 0⟩ else s

def result (s : Ledger.Slot) (c : Scope) (e : Evidence) : Ledger.Slot :=
  issue s (verdict s c e)

/-- Audit an observed slot without consulting the decision code.
    The sentinel denotes an unverifiable live slot and is never a byte count. -/
def excess (s : Ledger.Slot) (c : Scope) (e : Evidence) : Nat :=
  if live s then
    if bound s c e ∧ known s e then if needed c e then 0 else 4
    else Ledger.limit
  else 0

def offset (s : Ledger.Slot) (c : Scope) (e : Evidence) : Nat :=
  if excess s c e = 4 then 4 * c.slot else Ledger.limit

theorem classified (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    let k := verdict s c e
    (k = 0 ↔ ¬(live s ∧ bound s c e)) ∧
    (k = 1 ↔ (live s ∧ bound s c e) ∧ known s e ∧ needed c e) ∧
    (k = 6 ↔ (live s ∧ bound s c e) ∧ known s e ∧ ¬needed c e) ∧
    (k = 7 ↔ (live s ∧ bound s c e) ∧ ¬known s e) := by
  by_cases h : live s ∧ bound s c e
  · by_cases k : known s e
    · by_cases n : needed c e <;> simp [verdict, h, k, n]
    · simp [verdict, h, k]
  · simp [verdict, h]

theorem range (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    let k := verdict s c e
    k = 0 ∨ k = 1 ∨ k = 6 ∨ k = 7 := by
  unfold verdict
  split
  · split
    · split <;> decide
    · decide
  · decide

theorem stale (s : Ledger.Slot) (c : Scope) (e : Evidence)
    (h : e.slot ≠ c.slot ∨ e.owner ≠ c.owner ∨ e.gen ≠ s.gen ∨ e.revision ≠ c.revision) :
    verdict s c e = 0 ∧ result s c e = s := by
  have deny : ¬bound s c e := by unfold bound; omega
  simp [result, issue, verdict, deny]

theorem outside (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : ¬live s) :
    verdict s c e = 0 ∧ result s c e = s ∧ excess s c e = 0 := by
  simp [result, issue, verdict, excess, h]

theorem retained (s : Ledger.Slot) (c : Scope) (e : Evidence)
    (h : live s ∧ bound s c e) (k : known s e) (n : needed c e) :
    verdict s c e = 1 ∧ result s c e = s ∧ excess s c e = 0 := by
  have yes := (classified s c e).2.1.mpr ⟨h, k, n⟩
  exact ⟨yes, by simp [result, yes, issue], by simp [excess, h.1, h.2, k, n]⟩

theorem terminated (s : Ledger.Slot) (c : Scope) (e : Evidence)
    (h : live s ∧ bound s c e) (k : known s e)
    (endUse : e.grant = 0 ∨ e.holder = 0 ∨ e.holder = 2 ∨ e.deadline ≤ c.now) :
    verdict s c e = 6 := by
  apply (classified s c e).2.2.1.mpr
  exact ⟨h, k, by unfold needed; omega⟩

theorem atLimit (s : Ledger.Slot) (c : Scope) (e : Evidence)
    (now : c.now = Ledger.limit) (bounded : e.deadline ≤ Ledger.limit) :
    verdict s c e ≠ 1 := by
  intro keep
  have later := ((classified s c e).2.1.mp keep).2.2.2.2
  omega

theorem uncertain (s : Ledger.Slot) (c : Scope) (e : Evidence)
    (h : live s ∧ bound s c e)
    (bad : e.used ≠ s.used ∨ 1 < e.grant ∨ 2 < e.holder) :
    verdict s c e = 7 ∧ excess s c e = Ledger.limit := by
  have k : ¬known s e := by unfold known; omega
  exact ⟨(classified s c e).2.2.2.mpr ⟨h, k⟩, by simp [excess, h.1, h.2, k]⟩

theorem excessExact (s : Ledger.Slot) (c : Scope) (e : Evidence) :
    excess s c e = 4 ↔ verdict s c e = 6 := by
  rw [(classified s c e).2.2.1]
  by_cases a : live s
  · by_cases b : bound s c e
    · by_cases k : known s e
      · by_cases n : needed c e <;> simp [excess, a, b, k, n]
      · simp [excess, a, b, k, Ledger.limit]
    · simp [excess, a, b, Ledger.limit]
  · simp [excess, a]

theorem pinpoint (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : excess s c e = 4) :
    offset s c e = 4 * c.slot ∧ offset s c e + 4 ≤ 8 ∧ e.slot = c.slot ∧ e.gen = s.gen := by
  have b := ((classified s c e).2.2.1.mp ((excessExact s c e).mp h)).1.2
  unfold bound at b
  rw [offset, ite_eq_left h]
  omega

theorem drain (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : verdict s c e = 6) :
    result s c e = {s with phase := if s.phase = 3 then 5 else 4} := by
  have a := ((classified s c e).2.2.1.mp h).1.1
  rcases a with idle | busy <;>
    simp_all [result, issue, Ledger.step, Ledger.accepts, Ledger.matchesTag, Ledger.route]

theorem quarantine (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : verdict s c e = 7) :
    result s c e = {s with phase := 6} := by
  have a := ((classified s c e).2.2.2.mp h).1.1
  rcases a with idle | busy <;>
    simp_all [result, issue, Ledger.step, Ledger.accepts, Ledger.matchesTag, Ledger.route]

theorem settled (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : verdict s c e ≠ 0) :
    excess (result s c e) c e = 0 := by
  rcases range s c e with denied | keep | close | lost
  · exact (h denied).elim
  · obtain ⟨a, k, n⟩ := (classified s c e).2.1.mp keep
    rw [(retained s c e a k n).2.1]
    exact (retained s c e a k n).2.2
  · rw [drain s c e close]
    by_cases busy : s.phase = 3 <;> simp [excess, live, busy]
  · rw [quarantine s c e lost]
    simp [excess, live]

theorem noEarlyFree (s : Ledger.Slot) (c : Scope) (e : Evidence) (a : live s) :
    (result s c e).phase ≠ 0 := by
  rcases range s c e with denied | keep | close | lost
  · simp only [result, denied]
    change s.phase ≠ 0
    unfold live at a
    omega
  · simp only [result, keep]
    change s.phase ≠ 0
    unfold live at a
    omega
  · rw [drain s c e close]
    by_cases busy : s.phase = 3 <;> simp [busy]
  · rw [quarantine s c e lost]
    change (6 : Nat) ≠ 0
    decide

theorem validAfter (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : Ledger.valid s) :
    Ledger.valid (result s c e) := by
  unfold result issue
  split
  · exact Ledger.preserves _ _ h
  · exact h

theorem budget (s : Ledger.Slot) (c : Scope) (e : Evidence) (h : Ledger.valid s) :
    (Ledger.account (result s c e).phase).sum = 4 := by
  have total : ∀ i : Fin 7, (Ledger.account i.val).sum = 4 := by decide
  exact total ⟨_, Nat.lt_succ_of_le (validAfter s c e h).1⟩

theorem pairedWitness :
    let s : Ledger.Slot := ⟨2,17,3,4⟩
    let l : Scope := ⟨0,31,5,20⟩
    let r : Scope := ⟨1,32,5,20⟩
    let ended : Evidence := ⟨0,31,17,5,4,100,1,0⟩
    let cold : Evidence := ⟨1,32,17,5,4,100,1,1⟩
    (Ledger.totals ⟨s,s⟩).sum = 8 ∧ excess s l ended = 4 ∧ offset s l ended = 0 ∧
    (result s l ended).phase = 4 ∧ result s r cold = s ∧
    Ledger.totals ⟨result s l ended, result s r cold⟩ = [0,0,4,4,0] := by decide

theorem inFlightWitness :
    let s : Ledger.Slot := ⟨3,17,3,3⟩
    let c : Scope := ⟨1,32,5,20⟩
    let e : Evidence := ⟨1,32,17,5,3,100,1,2⟩
    excess s c e = 4 ∧ offset s c e = 4 ∧
    result s c e = ⟨5,17,3,3⟩ ∧ excess (result s c e) c e = 0 := by decide

end Use
