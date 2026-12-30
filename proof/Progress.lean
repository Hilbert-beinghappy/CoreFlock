import Visit
namespace Progress
open Visit
structure Record where
  attempt : Nat
  seq : Nat
  id : Nat
  input : Nat
  finalVersion : Nat
  evict : Nat
  outbound : Nat
  verified : Nat
  deriving DecidableEq

def expected (n a c : Nat) : Record :=
  let g := (c-1)/n
  let i := (c-1)%n
  let pass := g/2+1
  let side := g%2
  ⟨a,c,block n pass side i,pass,2,
    if side = 1 then block n pass 0 i else 4294967295,
    if side = 1 then 2 else 0,1⟩

def step (n a c : Nat) (e : Record) : Nat :=
  if supported n ∧ a ≠ 0 ∧ 0 < c ∧ c ≤ 4*n ∧ e = expected n a c then c+1 else 0

theorem exact (n a c : Nat) (e : Record) : step n a c e ≠ 0 ↔
    supported n ∧ a ≠ 0 ∧ 0 < c ∧ c ≤ 4*n ∧ e = expected n a c := by
  simp [step]

theorem advance (n a c : Nat) (e : Record) (h : step n a c e ≠ 0) :
    step n a c e = c+1 ∧ e.attempt = a ∧ e.seq = c ∧ e.verified = 1 := by
  have ok := (exact n a c e).mp h
  rw [step,ite_eq_left ok]
  rw [ok.2.2.2.2]
  simp [expected]

theorem replay (n a c : Nat) (e : Record) (h : step n a c e ≠ 0) :
    step n a (step n a c e) e = 0 := by
  apply Classical.byContradiction; intro again
  have f := advance n a c e h
  have g := advance n a _ e again
  omega

theorem stopped (n a : Nat) (e : Record) : step n a 0 e = 0 := by simp [step]
theorem terminal (n a : Nat) (e : Record) : step n a (4*n+1) e = 0 := by unfold step; split <;> omega

theorem prefixCount (n a : Nat) (es : List Record)
    (h : es.foldl (step n a) 1 ≠ 0) :
    es.foldl (step n a) 1 = es.length+1 := by
  suffices all : ∀ (xs : List Record) (c : Nat), xs.foldl (step n a) c ≠ 0 →
      c ≠ 0 ∧ xs.foldl (step n a) c = c + xs.length by
    have r := (all es 1 h).2
    omega
  intro xs
  induction xs with
  | nil => simp
  | cons e rest ih =>
    intro c hc
    simp only [List.foldl_cons,List.length_cons] at *
    have t := ih _ hc
    have s := (advance n a c e t.1).1
    have b := (exact n a c e).mp t.1
    omega
end Progress
