import Ledger

namespace Lease

structure State where
  mode : Nat
  boot : Nat
  slot : Ledger.Slot
  deriving DecidableEq, Repr

structure Event where
  kind : Nat
  boot : Nat
  gen : Nat
  evidence : Nat

def initial : State := ⟨0, 1, Ledger.empty⟩

def phase : Nat → Nat
  | 1 => 1
  | 2 | 4 | 5 => 2
  | 3 => 3
  | 6 => 5
  | 7 | 9 => 6
  | 8 | 10 => 4
  | _ => 0

def original (m : Nat) : Nat := if m = 5 ∨ m = 9 ∨ m = 10 ∨ m = 11 then 0 else 1
def writer (m : Nat) : Nat := if m = 0 then 1 else if m = 5 then 2 else 0

/-- Next directory mode and B's Ledger operation. Code 10 leaves B unchanged. -/
def route (m k : Nat) : Nat × Nat :=
  match m, k with
  | 0, 0 => (1, 0)
  | 1, 1 => (2, 1)
  | 2, 2 => (3, 4)
  | 3, 3 => (4, 5)
  | 4, 4 => (5, 10)
  | 1, 5 => (7, 6)
  | 2, 5 | 4, 5 => (8, 6)
  | 3, 5 => (6, 6)
  | 5, 5 => (9, 7)
  | 0, 6 | 0, 9 => (12, 10)
  | 1, 6 | 1, 9 | 2, 6 | 2, 9 | 3, 6 | 3, 9
  | 4, 6 | 4, 9 | 6, 6 | 6, 9 | 8, 6 | 8, 9 => (7, 7)
  | 5, 6 | 5, 9 | 10, 6 | 10, 9 => (9, 7)
  | 6, 7 => (8, 5)
  | 7, 7 => (8, 9)
  | 9, 7 => (10, 9)
  | 8, 8 => (0, 8)
  | 10, 8 => (11, 8)
  | 12, 10 => (0, 10)
  | 1, 11 => (0, 2)
  | 1, 12 => (8, 3)
  | _, _ => (m, 10)

def localEvent (s : Ledger.Slot) (op : Nat) : Ledger.Event :=
  if op = 0 then ⟨0, s.gen + 1, 0, 4⟩
  else if op = 4 then ⟨4, s.gen, s.seq + 1, 0⟩
  else ⟨op, s.gen, s.seq, 0⟩

def advance (s : State) (k : Nat) : State :=
  let p := route s.mode k
  ⟨p.1, if k = 9 then s.boot + 1 else s.boot, Ledger.step s.slot (localEvent s.slot p.2)⟩

def permitted (s : State) (e : Event) : Prop :=
  e.evidence = 1 ∧ e.boot = s.boot ∧ e.gen = s.slot.gen ∧ s.boot < Ledger.limit ∧
  (advance s e.kind).slot.phase = phase (advance s e.kind).mode

instance (s : State) (e : Event) : Decidable (permitted s e) := by
  unfold permitted
  infer_instance

def step (s : State) (e : Event) := if permitted s e then advance s e.kind else s

def valid (s : State) : Prop :=
  s.mode ≤ 12 ∧ 0 < s.boot ∧ s.boot ≤ Ledger.limit ∧
  Ledger.valid s.slot ∧ s.slot.phase = phase s.mode

theorem initialValid : valid initial := by
  exact ⟨by decide, by decide, by decide, Ledger.initialValid.1, rfl⟩

theorem modeBound (m k : Nat) (h : m ≤ 12) : (route m k).1 ≤ 12 := by
  unfold route
  split <;> omega

theorem preserves (s : State) (e : Event) (hs : valid s) : valid (step s e) := by
  unfold step
  split
  · rename_i h
    obtain ⟨_, _, _, hb, hp⟩ := h
    obtain ⟨hm, hb0, _, hv, _⟩ := hs
    refine ⟨modeBound _ _ hm, ?_, ?_, Ledger.preserves _ _ hv, hp⟩
    all_goals simp only [advance]; split <;> omega
  · exact hs

theorem reachable (xs : List Event) (s : State) (hs : valid s) : valid (xs.foldl step s) := by
  induction xs generalizing s with
  | nil => exact hs
  | cons x xs ih => exact ih _ (preserves s x hs)

theorem charged (s : State) (hs : valid s) : (Ledger.account s.slot.phase).sum = 4 := by
  have h : ∀ p : Fin 7, (Ledger.account p.val).sum = 4 := by decide
  exact h ⟨s.slot.phase, Nat.lt_succ_of_le hs.2.2.2.1.1⟩

theorem stale (s : State) (e : Event)
    (bad : e.evidence ≠ 1 ∨ e.boot ≠ s.boot ∨ e.gen ≠ s.slot.gen ∨ s.boot ≥ Ledger.limit) :
    step s e = s := by
  unfold step
  split
  · rename_i h
    unfold permitted at h
    omega
  · rfl

theorem singleWriter (m : Nat) :
    (writer m = 1 ↔ m = 0) ∧ (writer m = 2 ↔ m = 5) ∧ ¬(writer m = 1 ∧ writer m = 2) := by
  unfold writer
  split <;> (try split) <;> omega

theorem transfer (m k : Nat) :
    original (route m k).1 = original m ∨ (m = 4 ∧ k = 4 ∧ (route m k).1 = 5) := by
  unfold route
  split <;> simp_all [original]

theorem keepUntilCommit (s : State) (e : Event)
    (change : original (step s e).mode ≠ original s.mode) :
    permitted s e ∧ s.mode = 4 ∧ e.kind = 4 ∧ (step s e).mode = 5 := by
  by_cases h : permitted s e
  · rw [step, ite_eq_left h] at change ⊢
    exact ⟨h, (transfer s.mode e.kind).resolve_left change⟩
  · simp [step, h] at change

theorem verifiedOnly (s : State) (e : Event) (before : s.mode ≠ 4) (after : (step s e).mode = 4) :
    s.mode = 3 ∧ e.kind = 3 ∧ permitted s e := by
  have graph (m k : Nat) : (route m k).1 = 4 → m = 4 ∨ (m = 3 ∧ k = 3) := by
    unfold route
    split <;> simp_all
  unfold step at after
  split at after
  · rename_i h
    have edge := (graph s.mode e.kind after).resolve_left before
    exact ⟨edge.1, edge.2, h⟩
  · contradiction

theorem hazard (s : State) (e : Event) (b : Ledger.blocked s.slot.phase)
    (missing : e.kind ≠ 3 ∧ e.kind ≠ 7) : Ledger.blocked (step s e).slot.phase := by
  unfold step
  split
  · apply Ledger.hazard _ _ b
    intro h
    have hop : (route s.mode e.kind).2 ≠ 5 ∧ (route s.mode e.kind).2 ≠ 9 := by
      unfold route
      split <;> omega
    have bad := h.2
    unfold localEvent at bad
    split at bad <;> (try split at bad) <;> simp_all
  · exact b

/-- Agent-supplied receipts never override B's phase. -/
theorem noRenewal (s : State) (e : Event) (b : Ledger.blocked s.slot.phase)
    (reserve : e.kind = 0) : (step s e).slot.phase ≠ 0 := by
  have h := hazard s e b (by omega)
  unfold Ledger.blocked at h
  omega

def issue (s : State) (k : Nat) := step s ⟨k, s.boot, s.slot.gen, 1⟩

theorem closedToReservation (s : State) (e : Event) (closed : s.mode ≠ 0) (k : e.kind = 0) :
    step s e = s := by
  have stay : route s.mode 0 = (s.mode, 10) := by
    unfold route
    split <;> first | rfl | omega
  have idle : Ledger.route s.slot.phase 10 = s.slot.phase := by
    unfold Ledger.route
    split <;> omega
  unfold step
  split
  · simp [advance, k, stay, localEvent, Ledger.step, Ledger.accepts, idle]
  · rfl

theorem localPhase (s : Ledger.Slot) (op : Nat) (h0 : op ≠ 0) (h4 : op ≠ 4) :
    (Ledger.step s (localEvent s op)).phase = Ledger.route s.phase op := by
  by_cases h : Ledger.route s.phase op = s.phase
  · simp [localEvent, h0, h4, Ledger.step, Ledger.accepts, h]
  · simp [localEvent, h0, h4, Ledger.step, Ledger.accepts, Ledger.matchesTag, h]

theorem service (s : State) (hs : valid s) (live : s.boot < Ledger.limit)
    (k : Nat) (lo : 5 ≤ k) (hi : k ≤ 10) : issue s k = advance s k := by
  have graph : ∀ i : Fin 13, ∀ j : Fin 6,
      let r := route i.val (j.val + 5)
      r.2 ≠ 0 ∧ r.2 ≠ 4 ∧ Ledger.route (phase i.val) r.2 = phase r.1 := by decide
  have spec : (route s.mode k).2 ≠ 0 ∧ (route s.mode k).2 ≠ 4 ∧
      Ledger.route (phase s.mode) (route s.mode k).2 = phase (route s.mode k).1 := by
    have t := graph ⟨s.mode, Nat.lt_succ_of_le hs.1⟩ ⟨k - 5, by omega⟩
    simpa only [Nat.sub_add_cancel lo] using t
  unfold issue step
  apply ite_eq_left
  refine ⟨rfl, rfl, rfl, live, ?_⟩
  simp only [advance, localPhase s.slot _ spec.1 spec.2.1, hs.2.2.2.2, spec.2.2]

theorem revoke (s : State) (hs : valid s) (live : s.boot < Ledger.limit) (busy : s.slot.phase ≠ 0) :
    writer (issue s 5).mode = 0 ∧ writer (issue s 6).mode = 0 ∧ (issue s 6).slot.phase = 6 := by
  have graph : ∀ i : Fin 13, phase i.val ≠ 0 →
      writer (route i.val 5).1 = 0 ∧ writer (route i.val 6).1 = 0 ∧
      phase (route i.val 6).1 = 6 := by decide
  have h := (preserves s ⟨6, s.boot, s.slot.gen, 1⟩ hs).2.2.2.2
  change (issue s 6).slot.phase = phase (issue s 6).mode at h
  rw [h, service s hs live 5 (by decide) (by decide), service s hs live 6 (by decide) (by decide)]
  rw [hs.2.2.2.2] at busy
  exact graph ⟨s.mode, Nat.lt_succ_of_le hs.1⟩ busy

theorem reboot (s : State) (hs : valid s) (live : s.boot < Ledger.limit) :
    (issue s 9).boot = s.boot + 1 ∧ writer (issue s 9).mode = 0 ∧
    ((issue s 9).slot.phase = 6 ∨ s.slot.phase = 0) := by
  have graph : ∀ i : Fin 13, writer (route i.val 9).1 = 0 ∧
      (phase (route i.val 9).1 = 6 ∨ phase i.val = 0) := by decide
  have h := (preserves s ⟨9, s.boot, s.slot.gen, 1⟩ hs).2.2.2.2
  change (issue s 9).slot.phase = phase (issue s 9).mode at h
  rw [h, hs.2.2.2.2, service s hs live 9 (by decide) (by decide)]
  exact ⟨rfl, graph ⟨s.mode, Nat.lt_succ_of_le hs.1⟩⟩

def retire (s : State) := issue (issue (issue (issue s 5) 7) 8) 10

theorem recovery (s : State) (hs : valid s) (live : s.boot < Ledger.limit) :
    (retire s).slot.phase = 0 ∧ ((retire s).mode = 0 ∨ (retire s).mode = 11) := by
  have graph : ∀ i : Fin 13,
      let m := (route (route (route (route i.val 5).1 7).1 8).1 10).1
      phase m = 0 ∧ (m = 0 ∨ m = 11) := by decide
  have next (x : State) (hx : valid x) (l : x.boot < Ledger.limit) (k : Nat)
      (a : 5 ≤ k) (b : k ≤ 10) (n : k ≠ 9) :
      valid (issue x k) ∧ (issue x k).boot < Ledger.limit ∧
      (issue x k).mode = (route x.mode k).1 := by
    refine ⟨preserves _ _ hx, ?_⟩
    rw [service x hx l k a b]
    simp [advance, n, l]
  obtain ⟨h1, l1, a⟩ := next s hs live 5 (by decide) (by decide) (by decide)
  obtain ⟨h2, l2, b⟩ := next _ h1 l1 7 (by decide) (by decide) (by decide)
  obtain ⟨h3, l3, c⟩ := next _ h2 l2 8 (by decide) (by decide) (by decide)
  obtain ⟨h4, _, d⟩ := next _ h3 l3 10 (by decide) (by decide) (by decide)
  unfold retire
  rw [h4.2.2.2.2, d, c, b, a]
  exact graph ⟨s.mode, Nat.lt_succ_of_le hs.1⟩

theorem commitExample : ([0,1,2,3,4] : List Nat).foldl issue initial = ⟨5,1,⟨2,1,1,4⟩⟩ := by rfl
theorem rejectExample : issue ⟨3,1,⟨3,1,1,4⟩⟩ 4 = ⟨3,1,⟨3,1,1,4⟩⟩ := by rfl

end Lease
