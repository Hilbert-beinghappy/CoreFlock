import Std

namespace Ledger

abbrev limit : Nat := 4294967295

@[ext] structure Slot where
  phase : Nat
  gen : Nat
  seq : Nat
  used : Nat
  deriving DecidableEq, Repr

structure Event where
  kind : Nat
  gen : Nat
  seq : Nat
  size : Nat
  deriving DecidableEq, Repr

def empty : Slot := ⟨0, 0, 0, 0⟩

/-- The complement of these edges is refusal. No accepting self-loops. -/
def route (p k : Nat) : Nat :=
  match p, k with
  | 0, 0 => 1
  | 1, 1 => 2
  | 1, 2 => 0
  | 1, 3 => 4
  | 2, 4 => 3
  | 3, 5 => 2
  | 5, 5 => 4
  | 1, 6 => 6
  | 2, 6 => 4
  | 3, 6 => 5
  | 1, 7 | 2, 7 | 3, 7 | 4, 7 | 5, 7 => 6
  | 4, 8 => 0
  | 6, 9 => 4
  | _, _ => p

def matchesTag (s : Slot) (e : Event) : Prop :=
  if e.kind = 0 then
    s.gen < limit ∧ e.gen = s.gen + 1 ∧ e.seq = 0 ∧ 1 ≤ e.size ∧ e.size ≤ 4
  else
    e.gen = s.gen ∧ e.size = 0 ∧
      (if e.kind = 4 then s.seq < limit ∧ e.seq = s.seq + 1 else e.seq = s.seq)

instance (s : Slot) (e : Event) : Decidable (matchesTag s e) := by
  unfold matchesTag
  infer_instance

def accepts (s : Slot) (e : Event) : Prop :=
  matchesTag s e ∧ route s.phase e.kind ≠ s.phase

instance (s : Slot) (e : Event) : Decidable (accepts s e) := by
  unfold accepts
  infer_instance

def step (s : Slot) (e : Event) : Slot :=
  if accepts s e then
    let q := route s.phase e.kind
    ⟨q, e.gen, e.seq, if q = 0 then 0 else if e.kind = 0 then e.size else s.used⟩
  else s

structure Pool where
  left : Slot
  right : Slot
  deriving DecidableEq, Repr

def initial : Pool := ⟨empty, empty⟩

def applyAt (b : Pool) (i : Nat) (e : Event) : Pool :=
  match i with
  | 0 => { b with left := step b.left e }
  | 1 => { b with right := step b.right e }
  | _ => b

def valid (s : Slot) : Prop :=
  s.phase ≤ 6 ∧ s.gen ≤ limit ∧ s.seq ≤ limit ∧ s.used ≤ 4 ∧
  (s.phase = 0 ↔ s.used = 0) ∧ (s.phase ≠ 0 → s.gen > 0)

def account (p : Nat) : List Nat :=
  [if p = 0 then 4 else 0, if p = 1 then 4 else 0,
   if p = 2 ∨ p = 3 then 4 else 0, if p = 4 ∨ p = 5 then 4 else 0,
   if p = 6 then 4 else 0]

def totals (b : Pool) : List Nat :=
  List.zipWith (· + ·) (account b.left.phase) (account b.right.phase)

theorem initialValid : valid initial.left ∧ valid initial.right := by
  simp [valid, initial, empty, limit]

theorem routeBounds (p k : Nat) (hp : p ≤ 6) :
    route p k ≤ 6 ∧ (route p k ≠ p → (p = 0 ↔ k = 0)) := by
  unfold route
  split <;> omega

theorem preserves (s : Slot) (e : Event) (hs : valid s) : valid (step s e) := by
  have bound := routeBounds s.phase e.kind hs.1
  unfold step
  split
  · rename_i ha
    obtain ⟨tag, changed⟩ := ha
    have fresh := bound.2 changed
    unfold matchesTag at tag
    unfold valid at *
    dsimp only
    split at tag
    · split <;> (try split) <;> omega
    · split at tag <;> split <;> (try split) <;> omega
  · exact hs

theorem poolPreserves (b : Pool) (i : Nat) (e : Event)
    (hb : valid b.left ∧ valid b.right) :
    valid (applyAt b i e).left ∧ valid (applyAt b i e).right := by
  unfold applyAt
  split
  · exact ⟨preserves _ _ hb.1, hb.2⟩
  · exact ⟨hb.1, preserves _ _ hb.2⟩
  · exact hb

theorem runValid (xs : List (Nat × Event)) (b : Pool) (hb : valid b.left ∧ valid b.right) :
    let t := xs.foldl (fun z a => applyAt z a.1 a.2) b
    valid t.left ∧ valid t.right := by
  induction xs generalizing b with
  | nil => exact hb
  | cons x xs ih => exact ih _ (poolPreserves b x.1 x.2 hb)

theorem reachable (xs : List (Nat × Event)) :
    let b := xs.foldl (fun b a => applyAt b a.1 a.2) initial
    valid b.left ∧ valid b.right := runValid xs initial initialValid

theorem conservation (b : Pool) (hb : valid b.left ∧ valid b.right) :
    (totals b).sum = 8 := by
  have h : ∀ p q : Fin 7, (List.zipWith (· + ·) (account p.val) (account q.val)).sum = 8 := by
    decide
  exact h ⟨b.left.phase, Nat.lt_succ_of_le hb.1.1⟩ ⟨b.right.phase, Nat.lt_succ_of_le hb.2.1⟩

theorem partition (i j x : Nat) (hi : i < 2) (_hj : j < 2)
    (a : 4 * i ≤ x ∧ x < 4 * i + 4) (c : 4 * j ≤ x ∧ x < 4 * j + 4) :
    i = j ∧ x < 8 := by omega

theorem covers (x : Nat) (hx : x < 8) :
    ∃ i : Nat, i < 2 ∧ 4 * i ≤ x ∧ x < 4 * i + 4 := by
  by_cases h : x < 4
  · exact ⟨0, by omega⟩
  · exact ⟨1, by omega⟩

theorem padding (s : Slot) (hs : valid s) (h : s.phase ≠ 0) :
    0 < s.used ∧ s.used + (4 - s.used) = 4 := by
  unfold valid at hs
  omega

theorem frame (b : Pool) (i : Nat) (e : Event) :
    (i ≠ 0 → (applyAt b i e).left = b.left) ∧
    (i ≠ 1 → (applyAt b i e).right = b.right) := by
  unfold applyAt
  split <;> simp_all

theorem refusal (s : Slot) (e : Event) (h : ¬accepts s e) : step s e = s := by
  simp [step, h]

theorem stale (s : Slot) (e : Event) (h : e.gen < s.gen ∨
    (e.gen = s.gen ∧ e.seq < s.seq)) : step s e = s := by
  apply refusal
  intro ha
  have t := ha.1
  unfold matchesTag at t
  split at t
  · omega
  · split at t <;> omega

theorem freshReservation (s : Slot) (e : Event) (ok : accepts s e) (h : e.kind = 0) :
    s.phase = 0 ∧ s.gen < limit ∧ (step s e).gen = s.gen + 1 ∧
    (step s e).phase = 1 ∧ (step s e).used = e.size ∧ 0 < e.size ∧ e.size ≤ 4 := by
  have t := ok.1
  simp only [matchesTag, h, ite_true] at t
  have ch := ok.2
  rw [h] at ch
  have hp : s.phase = 0 := by unfold route at ch; split at ch <;> omega
  simp [step, ok, hp, h, route, t.1, t.2.1, t.2.2.2.2]
  omega

theorem exclusive (s : Slot) (e : Event) (ok : accepts s e) (h : e.kind = 4) :
    s.phase = 2 ∧ (step s e).phase = 3 ∧ s.seq < limit ∧ (step s e).seq = s.seq + 1 := by
  have ch := ok.2
  rw [h] at ch
  have hp : s.phase = 2 := by unfold route at ch; split at ch <;> omega
  have t := ok.1
  simp [matchesTag, h] at t
  simp [step, ok, hp, h, route, t.2.2.1, t.2.2.2]

theorem freeEdge (p k : Nat) (was : p ≠ 0) (now : route p k = 0) :
    (p = 1 ∧ k = 2) ∨ (p = 4 ∧ k = 8) := by
  unfold route at now
  split at now <;> first | contradiction | simp_all

theorem onlyRelease (s : Slot) (e : Event) (was : s.phase ≠ 0) (now : (step s e).phase = 0) :
    accepts s e ∧ ((s.phase = 1 ∧ e.kind = 2) ∨ (s.phase = 4 ∧ e.kind = 8)) := by
  unfold step at now
  split at now
  · rename_i ok
    refine ⟨ok, ?_⟩
    exact freeEdge _ _ was now
  · contradiction

def blocked (p : Nat) : Prop := p = 3 ∨ p = 5 ∨ p = 6

theorem guardedRoute (p k : Nat) (h : blocked p) (hk : k ≠ 5 ∧ k ≠ 9) :
    blocked (route p k) := by
  unfold blocked at *
  unfold route
  split <;> first | contradiction | omega

/-- Only matched completion or explicit local reconciliation can discharge a hazard. -/
theorem hazard (s : Slot) (e : Event) (h : blocked s.phase)
    (absent : ¬(accepts s e ∧ (e.kind = 5 ∨ e.kind = 9))) :
    blocked (step s e).phase := by
  unfold step
  split
  · rename_i ok
    exact guardedRoute _ _ h ⟨fun hk => absent ⟨ok, .inl hk⟩, fun hk => absent ⟨ok, .inr hk⟩⟩
  · exact h

theorem monotoneTag (s : Slot) (e : Event) :
    s.gen < (step s e).gen ∨ (s.gen = (step s e).gen ∧ s.seq ≤ (step s e).seq) := by
  unfold step
  split
  · rename_i ok
    have t := ok.1
    unfold matchesTag at t
    dsimp only
    split at t
    · omega
    · split at t <;> omega
  · exact .inr ⟨rfl, Nat.le_refl _⟩

theorem revoke (s : Slot) (h : s.phase = 1 ∨ s.phase = 2 ∨ s.phase = 3) :
    let t := step s ⟨6, s.gen, s.seq, 0⟩
    (t.phase = 4 ∨ t.phase = 5 ∨ t.phase = 6) ∧ (s.phase = 3 → t.phase = 5) := by
  rcases h with h | h | h <;> simp [step, accepts, matchesTag, h, route]

/-- Only when the supervisor supplies the specified local evidence in order. -/
def recover (s : Slot) : Slot :=
  ([6, 5, 9, 8] : List Nat).foldl (fun t k => step t ⟨k, t.gen, t.seq, 0⟩) s

theorem closeProgress (s : Slot) (hs : valid s) : (recover s).phase = 0 := by
  rcases s with ⟨p, g, n, u⟩
  have hp : p ≤ 6 := hs.1
  have hh : p = 0 ∨ p = 1 ∨ p = 2 ∨ p = 3 ∨ p = 4 ∨ p = 5 ∨ p = 6 := by omega
  rcases hh with h|h|h|h|h|h|h <;> subst p <;>
    simp [recover, step, accepts, matchesTag, route]

theorem success : step (step empty ⟨0,1,0,3⟩) ⟨1,1,0,0⟩ = ⟨2,1,0,3⟩ := by rfl
theorem tooLarge : step empty ⟨0,1,0,5⟩ = empty := by rfl
theorem outstanding : step ⟨5,1,1,3⟩ ⟨8,1,1,0⟩ = ⟨5,1,1,3⟩ := by rfl
theorem exhausted : step ⟨0,limit,0,0⟩ ⟨0,0,0,1⟩ = ⟨0,limit,0,0⟩ := by rfl

theorem opExhausted : step ⟨2,1,limit,3⟩ ⟨4,1,0,0⟩ = ⟨2,1,limit,3⟩ := by rfl

theorem reborrow :
    let s := step (recover ⟨3,1,1,3⟩) ⟨0,2,0,4⟩
    let t := step s ⟨1,2,0,0⟩
    t = ⟨2,2,0,4⟩ ∧ step t ⟨5,1,1,0⟩ = t := by
  exact ⟨rfl, rfl⟩

end Ledger
