namespace Decimal
def limit : Nat := 18446744073709551615

def valid (v s c : Nat) : Prop :=
  ((s = 0 ∧ v = 0) ∨ (s = 1 ∧ v > 0)) ∧ 48 ≤ c ∧ c ≤ 57 ∧
  10*v + (c-48) ≤ limit
instance (v s c : Nat) : Decidable (valid v s c) := by unfold valid; infer_instance

def feed (v s c : Nat) : Nat × Nat :=
  if valid v s c then (10*v + (c-48),1) else (0,2)

theorem exact (v s c : Nat) : (feed v s c).2 = 1 ↔ valid v s c := by
  unfold feed
  split <;> simp_all
theorem stale (v c : Nat) : feed v 2 c = (0,2) := by simp [feed,valid]
theorem leading (c : Nat) : feed 0 1 c = (0,2) := by simp [feed,valid]
theorem cutoff (v c : Nat) (l : 48 ≤ c) (u : c ≤ 57) :
    10*v + (c-48) ≤ limit ↔
    v < 1844674407370955161 ∨ (v = 1844674407370955161 ∧ c ≤ 53) := by
  unfold limit
  omega
theorem bounded (v s c : Nat) : (feed v s c).1 ≤ limit := by
  unfold feed
  split
  · rename_i h
    exact h.2.2.2
  · exact Nat.zero_le _
def read (v s : Nat) : List Nat → Nat × Nat
  | [] => (v,s)
  | c::cs => read (feed v s c).1 (feed v s c).2 cs
theorem terminal (cs : List Nat) : read 0 2 cs = (0,2) := by
  induction cs with
  | nil => rfl
  | cons c cs ih => simp [read,stale,ih]
theorem append (v s : Nat) (xs ys : List Nat) :
    read v s (xs ++ ys) = read (read v s xs).1 (read v s xs).2 ys := by
  induction xs generalizing v s with
  | nil => rfl
  | cons x xs ih => simp only [List.cons_append,read,ih]
theorem boundary : feed 1844674407370955161 1 53 = (limit,1) ∧
    feed 1844674407370955161 1 54 = (0,2) := by decide
end Decimal
