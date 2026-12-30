import Authority
namespace Lane

def closed := 4294967295
def valid (lane bytes : Nat) : Prop :=
  bytes > 0 ∧ ((lane = 0 ∧ bytes ≤ 1024) ∨ (lane = 1 ∧ bytes ≤ 16384))
instance (l b : Nat) : Decidable (valid l b) := by unfold valid; infer_instance

def reserve (k t e c r next lane bytes : Nat) : Nat :=
  if Authority.remaining 1 k t e c r = 0 ∨ next > t then closed
  else if next ≤ e ∧ valid lane bytes then e+1 else 0

theorem permit (k t e c r n l b : Nat) :
    (reserve k t e c r n l b ≠ 0 ∧ reserve k t e c r n l b ≠ closed) ↔
    Authority.valid 1 k t e c r ∧ n ≤ e ∧ valid l b := by
  unfold reserve
  have h := Authority.fit 1 k t e c r
  unfold Authority.valid at *
  unfold closed
  split <;> try split
  all_goals by_cases w : valid l b <;> simp_all <;> omega

theorem exact (k t e c r n l b : Nat)
    (h : reserve k t e c r n l b ≠ 0 ∧ reserve k t e c r n l b ≠ closed) :
    reserve k t e c r n l b = e+1 ∧ k = 1 ∧ r = 0 ∧ e+c < t := by
  have a := (permit k t e c r n l b).mp h
  unfold Authority.valid at a
  unfold reserve at *
  split <;> try split
  all_goals simp_all <;> omega

theorem retry (k t e c r l b : Nat) : reserve k t e c r (e+1) l b ≠ e+1 ∨ e+1 = closed := by
  unfold reserve
  split <;> simp_all <;> omega

theorem latched (k t e c r l b : Nat) : reserve k t e c r closed l b = closed := by
  have h := Authority.fit 1 k t e c r
  unfold Authority.valid at h
  unfold reserve closed
  split <;> omega

def admitted (lane start : Nat) : Nat → List (Nat × Nat) → Prop
  | _, [] => True
  | next, (tick,bytes)::xs =>
    next ≤ tick ∧ start ≤ tick ∧ tick < start+1001 ∧ valid lane bytes ∧
    admitted lane start (tick+1) xs

theorem perLane (lane start next limit : Nat) (xs : List (Nat × Nat))
    (cap : ∀ b, valid lane b → b ≤ limit) (ok : admitted lane start next xs) :
    (xs.map Prod.snd).sum ≤ (start+1001 - max next start)*limit := by
  induction xs generalizing next with
  | nil => simp
  | cons x xs ih =>
    obtain ⟨tick,bytes⟩ := x
    simp only [admitted] at ok
    obtain ⟨a,b,c,d,h⟩ := ok
    have le : start+1001 - max (tick+1) start + 1 ≤ start+1001 - max next start := by omega
    have m := Nat.mul_le_mul_right limit le
    rw [Nat.add_mul, Nat.one_mul] at m
    have sub := ih (tick+1) h
    have v := cap bytes d
    simp only [List.map,List.sum_cons]
    omega

theorem rolling (start a b : Nat) (xs ys : List (Nat × Nat))
    (x : admitted 0 start a xs) (y : admitted 1 start b ys) :
    (xs.map Prod.snd).sum + (ys.map Prod.snd).sum ≤ 17425408 ∧ 17425408 ≤ 20971520 := by
  have c := perLane 0 start a 1024 xs (by intro v h; simp [valid] at h; omega) x
  have d := perLane 1 start b 16384 ys (by intro v h; simp [valid] at h; omega) y
  omega
end Lane
