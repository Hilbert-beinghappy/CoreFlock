namespace ViewSpan

def plan (size offset length active free : Nat) : Nat :=
  if size < offset ∨ size - offset < length then 0
  else if length = 0 then 2097154
  else if active ≠ 0 ∨ free = 0 then 2097153
  else min length (2097152 - offset % 2097152)

theorem reject (s o n a f : Nat) : plan s o n a f = 0 ↔ s < o + n := by
  unfold plan
  repeat' split
  all_goals omega

theorem empty (s o n a f : Nat) : plan s o n a f = 2097154 ↔ o ≤ s ∧ n = 0 := by
  unfold plan
  repeat' split
  all_goals omega

theorem busy (s o n a f : Nat) :
    plan s o n a f = 2097153 ↔ o + n ≤ s ∧ n > 0 ∧ (a ≠ 0 ∨ f = 0) := by
  unfold plan
  repeat' split
  all_goals omega

theorem segment (s o n a f : Nat) (h : 0 < plan s o n a f)
    (k : plan s o n a f ≤ 2097152) :
    a = 0 ∧ f > 0 ∧ o + n ≤ s ∧ plan s o n a f ≤ n ∧
    o % 2097152 + plan s o n a f ≤ 2097152 ∧
    (plan s o n a f = n ∨ o % 2097152 + plan s o n a f = 2097152) := by
  unfold plan at *
  repeat' split at *
  all_goals omega

theorem progress (s o n a f : Nat) (h : 0 < plan s o n a f)
    (k : plan s o n a f ≤ 2097152) :
    n - plan s o n a f < n ∧
    o + plan s o n a f + (n - plan s o n a f) = o + n ∧
    o + plan s o n a f ≤ s := by
  have hh := segment s o n a f h k
  omega

end ViewSpan
