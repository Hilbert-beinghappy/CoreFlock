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

def nextMode (m k b : Nat) : Nat :=
  if k = 8 ∧ m = 8 ∧ b = Ledger.limit then 12 else (route m k).1

theorem phaseAfter (m k b : Nat) : phase (nextMode m k b) = phase (route m k).1 := by
  unfold nextMode
  split
  · rename_i h
    simp [h.1, h.2.1, route, phase]
  · rfl

def advance (s : State) (k : Nat) : State :=
  let p := route s.mode k
  ⟨nextMode s.mode k s.boot, if k = 9 then s.boot + 1 else s.boot,
   Ledger.step s.slot (localEvent s.slot p.2)⟩

def window (b k : Nat) : Prop := b < Ledger.limit ∨ (b = Ledger.limit ∧ 5 ≤ k ∧ k ≤ 8)

instance (b k : Nat) : Decidable (window b k) := by
  unfold window
  infer_instance

def permitted (s : State) (e : Event) : Prop :=
  e.evidence = 1 ∧ e.boot = s.boot ∧ e.gen = s.slot.gen ∧ window s.boot e.kind ∧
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
    have hn := modeBound s.mode e.kind hm
    unfold window at hb
    refine ⟨?_, ?_, ?_, Ledger.preserves _ _ hv, hp⟩
    · simp only [advance, nextMode]
      split <;> omega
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
    (bad : e.evidence ≠ 1 ∨ e.boot ≠ s.boot ∨ e.gen ≠ s.slot.gen ∨ ¬window s.boot e.kind) :
    step s e = s := by
  unfold step
  split
  · rename_i h
    unfold permitted window at h
    unfold window at bad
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
    change original (nextMode s.mode e.kind s.boot) ≠ original s.mode at change
    by_cases tip : e.kind = 8 ∧ s.mode = 8 ∧ s.boot = Ledger.limit
    · rw [nextMode, ite_eq_left tip, tip.2.1] at change
      exact (change rfl).elim
    · simp only [advance, nextMode, ite_eq_right tip] at change ⊢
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
    have target : (route s.mode e.kind).1 = 4 := by
      change nextMode s.mode e.kind s.boot = 4 at after
      unfold nextMode at after
      split at after <;> first | exact after | contradiction
    have edge := (graph s.mode e.kind target).resolve_left before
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
  · simp [advance, nextMode, k, stay, localEvent, Ledger.step, Ledger.accepts, idle]
  · rfl

theorem localPhase (s : Ledger.Slot) (op : Nat) (h0 : op ≠ 0) (h4 : op ≠ 4) :
    (Ledger.step s (localEvent s op)).phase = Ledger.route s.phase op := by
  by_cases h : Ledger.route s.phase op = s.phase
  · simp [localEvent, h0, h4, Ledger.step, Ledger.accepts, h]
  · simp [localEvent, h0, h4, Ledger.step, Ledger.accepts, Ledger.matchesTag, h]

theorem localService (s : State) (hs : valid s) (k : Nat) (lo : 5 ≤ k) (hi : k ≤ 10)
    (live : window s.boot k) : issue s k = advance s k := by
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
  simp only [advance, phaseAfter, localPhase s.slot _ spec.1 spec.2.1, hs.2.2.2.2, spec.2.2]

theorem service (s : State) (hs : valid s) (live : s.boot < Ledger.limit)
    (k : Nat) (lo : 5 ≤ k) (hi : k ≤ 10) : issue s k = advance s k :=
  localService s hs k lo hi (.inl live)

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
    simp [advance, nextMode, n, l, Nat.ne_of_lt l]
  obtain ⟨h1, l1, a⟩ := next s hs live 5 (by decide) (by decide) (by decide)
  obtain ⟨h2, l2, b⟩ := next _ h1 l1 7 (by decide) (by decide) (by decide)
  obtain ⟨h3, l3, c⟩ := next _ h2 l2 8 (by decide) (by decide) (by decide)
  obtain ⟨h4, _, d⟩ := next _ h3 l3 10 (by decide) (by decide) (by decide)
  unfold retire
  rw [h4.2.2.2.2, d, c, b, a]
  exact graph ⟨s.mode, Nat.lt_succ_of_le hs.1⟩

theorem commitExample : ([0,1,2,3,4] : List Nat).foldl issue initial = ⟨5,1,⟨2,1,1,4⟩⟩ := by rfl
theorem rejectExample : issue ⟨3,1,⟨3,1,1,4⟩⟩ 4 = ⟨3,1,⟨3,1,1,4⟩⟩ := by rfl

/-- A syntactically valid Ledger slot is not necessarily a replayable lease. -/
def ticket (m n : Nat) : Prop :=
  n ≤ 1 ∧ ((m = 1 ∨ m = 2) → n = 0) ∧
  ((m = 3 ∨ m = 4 ∨ m = 5 ∨ m = 6 ∨ m = 9 ∨ m = 10 ∨ m = 11) → n = 1)

def exactState (s : State) : Prop :=
  valid s ∧ (s.slot.used = 0 ∨ s.slot.used = 4) ∧ ticket s.mode s.slot.seq ∧
  (s.boot = Ledger.limit → 7 ≤ s.mode)

def newSeq (op n : Nat) := if op = 0 then 0 else if op = 4 then n + 1 else n

theorem ticketRoute (m k b n : Nat) (h : ticket m n) :
    ticket (nextMode m k b) (newSeq (route m k).2 n) := by
  unfold nextMode
  split
  · rename_i edge
    simp [edge.1, edge.2.1, route, newSeq, ticket, h.1]
  · unfold route
    split <;> simp_all [ticket, newSeq] <;> omega

theorem sequence (s : State) (k : Nat) (hs : valid s)
    (linked : (advance s k).slot.phase = phase (advance s k).mode) :
    (advance s k).slot.seq = newSeq (route s.mode k).2 s.slot.seq := by
  have special (m a : Nat) :
      (route m a).2 = 0 ∨ (route m a).2 = 4 → phase (route m a).1 ≠ phase m := by
    unfold route
    split <;> simp_all [phase]
  simp only [advance, phaseAfter, Ledger.step] at linked ⊢
  split at linked
  · rename_i ok
    rw [ite_eq_left ok]
    simp only [localEvent, newSeq]
    split <;> (try split) <;> rfl
  · rename_i no
    rw [ite_eq_right no]
    have neq := mt (special s.mode k) (fun h => h (linked.symm.trans hs.2.2.2.2))
    have n0 : (route s.mode k).2 ≠ 0 := fun h => neq (.inl h)
    have n4 : (route s.mode k).2 ≠ 4 := fun h => neq (.inr h)
    simp [newSeq, n0, n4]

theorem fullSlot (s : Ledger.Slot) (op : Nat) (h : s.used = 0 ∨ s.used = 4) :
    let t := Ledger.step s (localEvent s op)
    t.used = 0 ∨ t.used = 4 := by
  unfold Ledger.step
  split
  · unfold localEvent
    split <;> (try split) <;> simp_all <;> (try split) <;> omega
  · exact h

theorem terminalFloor (m k b : Nat) (hm : m ≤ 12) (hl : window b k)
    (prev : b = Ledger.limit → 7 ≤ m)
    (cur : (if k = 9 then b + 1 else b) = Ledger.limit) : 7 ≤ nextMode m k b := by
  have rebooted : ∀ i : Fin 13, 7 ≤ (route i.val 9).1 := by decide
  have cleanup : ∀ i : Fin 13, ∀ a : Fin 4, 7 ≤ i.val →
      7 ≤ nextMode i.val (a.val + 5) Ledger.limit := by decide
  split at cur
  · rename_i hk
    subst k
    exact rebooted ⟨m, Nat.lt_succ_of_le hm⟩
  · have h := prev cur
    subst b
    unfold window at hl
    have lo : 5 ≤ k := by omega
    have t := cleanup ⟨m, Nat.lt_succ_of_le hm⟩ ⟨k - 5, by omega⟩ h
    simpa only [Nat.sub_add_cancel lo] using t

theorem exactStep (s : State) (e : Event) (hs : exactState s) : exactState (step s e) := by
  have hv := preserves s e hs.1
  unfold step at hv ⊢
  split
  · rename_i h
    have link := h.2.2.2.2
    refine ⟨?_, fullSlot _ _ hs.2.1, ?_, terminalFloor _ _ _ hs.1.1 h.2.2.2.1 hs.2.2.2⟩
    · rw [ite_eq_left h] at hv
      exact hv
    · rw [sequence s e.kind hs.1 link]
      exact ticketRoute _ _ _ _ hs.2.2.1
  · exact hs

theorem replayExact (xs : List Event) : exactState (xs.foldl step initial) := by
  have run (ys : List Event) (s : State) (h : exactState s) : exactState (ys.foldl step s) := by
    induction ys generalizing s with
    | nil => exact h
    | cons a ys ih => exact ih _ (exactStep s a h)
  exact run xs initial ⟨initialValid, .inl rfl, by simp [initial, Ledger.empty, ticket],
    by simp [initial, Ledger.limit]⟩

def restore (xs : List Event) (record : State) (current : Bool) : Option State :=
  if current = true ∧ xs.foldl step initial = record then some record else none

theorem restoreExact (xs : List Event) (s : State) (current : Bool)
    (restored : restore xs s current = some s) :
    current = true ∧ xs.foldl step initial = s ∧ exactState s := by
  unfold restore at restored
  split at restored
  · rename_i h
    exact ⟨h.1, h.2, h.2 ▸ replayExact xs⟩
  · contradiction

theorem terminalCleanup (s : State) (hs : exactState s) (tip : s.boot = Ledger.limit) :
    let t := issue (issue s 7) 8
    t.boot = Ledger.limit ∧ t.slot.phase = 0 ∧ (t.mode = 11 ∨ t.mode = 12) := by
  have graph : ∀ i : Fin 13, 7 ≤ i.val →
      let m := nextMode (nextMode i.val 7 Ledger.limit) 8 Ledger.limit
      phase m = 0 ∧ (m = 11 ∨ m = 12) := by decide
  have first := localService s hs.1 7 (by decide) (by decide) (.inr ⟨tip, by decide, by decide⟩)
  have boot7 : (issue s 7).boot = Ledger.limit := by rw [first]; exact tip
  have h7 : valid (issue s 7) := preserves _ _ hs.1
  have last := localService _ h7 8 (by decide) (by decide) (.inr ⟨boot7, by decide, by decide⟩)
  have h8 : valid (issue (issue s 7) 8) := preserves _ _ h7
  dsimp only
  rw [h8.2.2.2.2, last, first]
  refine ⟨tip, ?_⟩
  simp only [advance, tip, show (7 : Nat) ≠ 9 by decide, ite_false]
  exact graph ⟨s.mode, Nat.lt_succ_of_le hs.1.1⟩ (hs.2.2.2 tip)

theorem finalReboot :
    let s := issue ⟨3,Ledger.limit - 1,⟨3,1,1,4⟩⟩ 9
    let t := issue (issue s 7) 8
    s = ⟨7,Ledger.limit,⟨6,1,1,4⟩⟩ ∧ t = ⟨12,Ledger.limit,⟨0,1,1,0⟩⟩ ∧
    issue t 10 = t ∧ issue t 0 = t ∧ issue t 9 = t := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

theorem recheck :
    let s := issue (issue ⟨7,1,⟨6,1,1,4⟩⟩ 7) 6
    s.mode = 7 ∧ step s ⟨7,1,1,0⟩ = s ∧ issue s 8 = s ∧ (issue s 7).mode = 8 := by
  exact ⟨rfl, rfl, rfl, rfl⟩

end Lease
