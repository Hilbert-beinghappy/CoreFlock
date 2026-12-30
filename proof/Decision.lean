namespace Decision

def valid (g i h j s e : Nat) : Prop :=
  0 < g ∧ 0 < i ∧ g = h ∧ i = j ∧ 1 ≤ s ∧ s ≤ 4 ∧ 1 ≤ e ∧ (e ≤ s ∨ e = 4)

instance (g i h j s e : Nat) : Decidable (valid g i h j s e) := by
  unfold valid
  infer_instance

def step (g i h j s e : Nat) : Nat :=
  if valid g i h j s e then (if s = e ∧ e < 4 then s+1 else s) else 0

theorem acceptance (g i h j s e : Nat) : step g i h j s e ≠ 0 ↔ valid g i h j s e := by
  unfold step valid
  split <;> try split
  all_goals omega

theorem advance (g i h j s e : Nat) :
    s < step g i h j s e ↔ valid g i h j s e ∧ s = e ∧ e < 4 := by
  unfold step valid
  split <;> try split
  all_goals omega

theorem bounded (g i h j s e : Nat) (ok : step g i h j s e ≠ 0) :
    s ≤ step g i h j s e ∧ step g i h j s e ≤ s+1 ∧ step g i h j s e ≤ 4 := by
  have hvalid := (acceptance g i h j s e).mp ok
  unfold step
  rw [ite_eq_left hvalid]
  unfold valid at hvalid
  split <;> omega

theorem replay (g i h j s e : Nat) :
    step g i h j (step g i h j s e) e = step g i h j s e := by
  unfold step valid
  split <;> try split
  all_goals repeat' split
  all_goals omega

theorem query (g i h j s : Nat) (ok : valid g i h j s 4) :
    step g i h j s 4 = s := by simp [step,ok]

theorem frozen (g i h j e : Nat) : step g i h j 0 e = 0 := by simp [step,valid]

theorem stale (g i h j s e : Nat) (bad : g ≠ h ∨ i ≠ j) : step g i h j s e = 0 := by
  unfold step valid
  split <;> omega
end Decision
