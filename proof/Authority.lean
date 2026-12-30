namespace Authority
def valid (p k t e c r : Nat) : Prop :=
  ((p = 0 ∧ k ≤ 1 ∧ t ≤ 7200000) ∨ (p = 1 ∧ k = 1 ∧ t ≤ 18000000)) ∧
  c > 0 ∧ e+c < t ∧ r = 0
instance (p k t e c r : Nat) : Decidable (valid p k t e c r) := by unfold valid; infer_instance

def remaining (p k t e c r : Nat) := if valid p k t e c r then t-e-c else 0

theorem fit (p k t e c r : Nat) : remaining p k t e c r > 0 ↔ valid p k t e c r := by
  unfold remaining
  split <;> unfold valid at * <;> omega

theorem reserve (p k t e c r : Nat) (ok : remaining p k t e c r > 0) :
    remaining p k t e c r + e + c = t ∧ c > 0 ∧ r = 0 := by
  have h := (fit p k t e c r).mp ok
  rw [remaining,ite_eq_left h]
  unfold valid at h
  omega

theorem special (p k t e c r : Nat) (ok : remaining p k t e c r > 0) (late : t > 7200000) :
    p = 1 ∧ k = 1 ∧ t ≤ 18000000 := by
  rw [fit] at ok
  unfold valid at ok
  omega

theorem monotone (p k t e f c r : Nat) (h : e ≤ f) :
    remaining p k t f c r ≤ remaining p k t e c r := by
  unfold remaining
  split <;> split <;> unfold valid at * <;> omega

theorem revoked (p k t e c r : Nat) (h : r ≠ 0) : remaining p k t e c r = 0 := by
  simp [remaining,valid,h]
end Authority
