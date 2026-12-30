namespace Window
def required (n f x localMs : Nat) : Nat :=
  if n = 384 then 36*f + 72*x + 3*localMs else 144*f + 288*x + 3*localMs

def allowed (n f x l t : Nat) : Prop :=
  (n = 384 ∨ n = 1536) ∧ f > 0 ∧ x > 0 ∧ l > 0 ∧ required n f x l ≤ t
instance (n f x l t : Nat) : Decidable (allowed n f x l t) := by unfold allowed; infer_instance

def deadline (n f x l t : Nat) : Nat := if allowed n f x l t then required n f x l else 0

theorem exact (n f x l : Nat) (h : n = 384 ∨ n = 1536) :
    required n f x l = 3*((n/32)*f + (2*n/32)*x + l) := by
  rcases h with rfl | rfl <;> simp [required] <;> omega

theorem fit (n f x l t : Nat) : deadline n f x l t ≠ 0 ↔ allowed n f x l t := by
  unfold deadline
  split
  · rename_i h
    simp only [h,iff_true]
    unfold allowed at h
    unfold required
    split <;> omega
  · simp_all

theorem within (n f x l t : Nat) : deadline n f x l t ≤ t := by
  unfold deadline
  split
  · unfold allowed at *
    omega
  · omega

theorem overhead (n f x l t : Nat) (ok : deadline n f x l t ≠ 0) :
    3*l < deadline n f x l t := by
  have h := (fit n f x l t).mp ok
  rw [deadline,ite_eq_left h]
  unfold allowed at h
  unfold required
  split <;> omega

theorem slow : deadline 384 99586 130079 1 7200000 = 0 := by decide
end Window

namespace Window
theorem direct54 (l elapsed : Nat) :
    deadline 384 131824 149676 l (18000000-elapsed) ≠ 0 ↔
    l > 0 ∧ 3*l + elapsed ≤ 2477664 := by
  rw [fit]
  simp [allowed,required]
  omega

theorem lastMillisecond :
    deadline 384 131824 149676 825888 18000000 = 18000000 ∧
    deadline 384 131824 149676 825889 18000000 = 0 ∧
    deadline 384 131824 149676 825888 17999999 = 0 := by decide
end Window

namespace Window
theorem smallGate (f x l elapsed : Nat) :
    deadline 384 f x l (18000000-elapsed) ≠ 0 ↔
    f > 0 ∧ x > 0 ∧ l > 0 ∧ 36*(f+2*x) + 3*l + elapsed ≤ 18000000 := by
  rw [fit]
  simp [allowed,required]
  omega

theorem saturated (f x l t : Nat) (h : 500000 ≤ f+2*x) (cap : t ≤ 18000000) :
    deadline 384 f x l t = 0 := by
  apply Classical.byContradiction
  intro live
  have ok := (fit _ _ _ _ _).mp live
  unfold allowed required at ok
  simp at ok
  omega

theorem locked75 (l elapsed : Nat) :
    deadline 384 139719 217004 l (18000000-elapsed) = 0 :=
  saturated _ _ _ _ (by decide) (by omega)

theorem locked75Cost (l : Nat) :
    required 384 139719 217004 l = 20654172 + 3*l := by
  simp [required]
end Window
