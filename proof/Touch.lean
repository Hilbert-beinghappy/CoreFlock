import Std
namespace Touch

abbrev Memory := Nat → Nat
def allowed (pages tag : Nat) := 0 < pages && pages <= 200704 && tag <= 255
def head (i : Nat) := i * 4096
def written (n k : Nat) := ∃ i < n, k = head i

def pass (s : Memory) (tag : Nat) : Nat → Memory
  | 0 => s
  | n+1 => fun k => if k = head n then tag else pass s tag n k

def run (s : Memory) (n tag : Nat) : Nat × Memory :=
  if allowed n tag then (n,pass s tag n) else (0,s)

theorem order (i j : Nat) (h : i < j) : head i < head j := by
  unfold head
  omega

theorem fit (n tag i : Nat) (h : allowed n tag) (a : i < n) :
    head i + 4096 ≤ n * 4096 ∧ n * 4096 ≤ 822083584 ∧
    head i < 4294967296 ∧ i+1 < 4294967296 ∧ tag < 256 := by
  simp [allowed] at h
  unfold head
  omega

theorem unique (i j : Nat) (h : head i = head j) : i = j := by
  unfold head at h
  omega

theorem touched (s : Memory) (n tag k : Nat) (h : written n k) :
    pass s tag n k = tag := by
  induction n with
  | zero => obtain ⟨_,a,_⟩ := h; omega
  | succ n ih =>
    simp only [pass]
    split
    · rfl
    · rename_i ne
      obtain ⟨i,hi,rfl⟩ := h
      apply ih
      exact ⟨i,by unfold head at ne; omega,rfl⟩

theorem unchanged (s : Memory) (n tag k : Nat) (h : ¬written n k) :
    pass s tag n k = s k := by
  induction n with
  | zero => rfl
  | succ n ih =>
    have ne : k ≠ head n := fun he => h ⟨n,by omega,he⟩
    simp only [pass,ite_eq_right ne]
    apply ih
    rintro ⟨i,a,b⟩
    exact h ⟨i,by omega,b⟩

theorem interior (s : Memory) (n tag j offset : Nat) (a : 0 < offset) (b : offset < 4096) :
    pass s tag n (head j + offset) = s (head j + offset) := by
  apply unchanged
  rintro ⟨i,_,h⟩
  unfold head at h
  omega

theorem sameFrame (old new : Memory) (n : Nat) :
    (∀ j < n, ∀ o, 0 < o → o < 4096 → new (head j+o) = old (head j+o)) ↔
    (∀ x < 4096*n, x % 4096 ≠ 0 → new x = old x) := by
  unfold head
  constructor
  · intro h x hx r
    have b := h (x / 4096) (by omega) (x % 4096) (by omega) (by omega)
    rw [show x/4096 * 4096 + x%4096 = x by omega] at b
    exact b
  · intro h j hj o a b
    exact h (j*4096+o) (by omega) (by omega)

theorem flatFrame (s : Memory) (n tag : Nat) :
    ∀ x < 4096*n, x % 4096 ≠ 0 → pass s tag n x = s x :=
  (sameFrame s (pass s tag n) n).mp (fun j _ o a b => interior s n tag j o a b)

theorem outside (s : Memory) (n tag k : Nat) (a : n*4096 ≤ k) :
    pass s tag n k = s k := by
  apply unchanged
  rintro ⟨i,h,b⟩
  unfold head at b
  omega

theorem refuse (s : Memory) (n tag : Nat) (h : allowed n tag = false) :
    run s n tag = (0,s) := by simp [run,h]

theorem post (s : Memory) (n tag : Nat) (h : allowed n tag) :
    (run s n tag).1 = n ∧
    (∀ j < n, (run s n tag).2 (head j) = tag) ∧
    (∀ j < n, ∀ o, 0 < o → o < 4096 → (run s n tag).2 (head j+o) = s (head j+o)) ∧
    (∀ k, n*4096 ≤ k → (run s n tag).2 k = s k) := by
  rw [run,ite_eq_left h]
  exact ⟨rfl,fun j a => touched s n tag _ ⟨j,a,rfl⟩,
    fun j _ o a b => interior s n tag j o a b, outside s n tag⟩

theorem small : allowed 4096 165 = true ∧ 4096 * 4096 = 16777216 := by decide
theorem full : allowed 200704 255 = true ∧ 200704 * 4096 = 822083584 := by decide
theorem excess : allowed 200705 1 = false ∧ allowed 1 256 = false := by decide
end Touch
