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
