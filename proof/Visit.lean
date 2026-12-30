namespace Visit
def supported (n : Nat) := n = 384 ∨ n = 1536
instance (n : Nat) : Decidable (supported n) := by unfold supported; infer_instance

def block (n pass side i : Nat) : Nat :=
  if supported n ∧ i < n then
    match pass, side with
    | 1, 0 => i
    | 1, 1 => n + (5*i + 1) % n
    | 2, 0 => 2*n - 1 - i
    | 2, 1 => (7*i + 3) % n
    | _, _ => 4294967295
  else 4294967295

theorem firstUnique (n i j : Nat) (h : supported n) (a : i < n) (b : j < n)
    (e : block n 1 1 i = block n 1 1 j) : i = j := by
  simp [block,h,a,b] at e
  rcases h with rfl | rfl <;> omega

theorem secondUnique (n i j : Nat) (h : supported n) (a : i < n) (b : j < n)
    (e : block n 2 1 i = block n 2 1 j) : i = j := by
  simp [block,h,a,b] at e
  rcases h with rfl | rfl <;> omega

theorem localUnique (n i j : Nat) (h : supported n) (a : i < n) (b : j < n)
    (e : block n 2 0 i = block n 2 0 j) : i = j := by
  simp [block,h,a,b] at e
  omega

theorem halves (n i : Nat) (h : supported n) (a : i < n) :
    block n 1 0 i < n ∧ n ≤ block n 1 1 i ∧ block n 1 1 i < 2*n ∧
    n ≤ block n 2 0 i ∧ block n 2 0 i < 2*n ∧ block n 2 1 i < n := by
  rcases h with rfl | rfl <;> simp [block,supported,a] <;> omega

theorem reject (n pass side i : Nat) (bad : ¬supported n ∨ n ≤ i) :
    block n pass side i = 4294967295 := by
  rcases bad with h | h
  · simp [block,h]
  · simp [block,Nat.not_lt.mpr h]
end Visit
