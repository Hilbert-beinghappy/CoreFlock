import Std
namespace Mesh

inductive Node where
  | a | b | w | d | mac | outside
  deriving DecidableEq

inductive Family where
  | v4 | v6
  deriving DecidableEq

structure Address where
  node : Node
  family : Family

def workers := [Node.a,.b,.w,.d]
def inside (x : Address) := workers.contains x.node
def channels (p : Nat) := decide (47461 ≤ p ∧ p ≤ 47462)

def grants (s t : Address) (tcp : Bool) (p : Nat) : Bool :=
  (decide (p ≤ 47460) || decide (47463 ≤ p) || !tcp) ||
  (channels p && !inside t) || (channels p && inside s && inside t && s.node != t.node)

def capacity (s t : Address) :=
  (s.node == .a && t.node == .b) || (s.node == .b && t.node == .a)

theorem exactPorts (p : Nat) : channels p ↔ p = 47461 ∨ p = 47462 := by
  simp only [channels,decide_eq_true_eq]
  omega

theorem restricted (s t : Address) (p : Nat) (h : inside t) (hp : channels p) :
    grants s t true p = (inside s && s.node != t.node) := by
  have := (exactPorts p).mp hp
  have a : ¬p ≤ 47460 := by omega
  have b : ¬47463 ≤ p := by omega
  simp [grants,h,hp,a,b]

theorem selfExcluded (s t : Address) (p : Nat) (h : inside t) (hp : channels p)
    (same : s.node = t.node) : grants s t true p = false := by
  rw [restricted _ _ _ h hp]
  simp [same]

theorem onlyThree (t : Address) (h : inside t) :
    (workers.filter (· != t.node)).length = 3 := by
  cases t with
  | mk n f => cases n <;> first | rfl | contradiction

theorem macExcluded (t : Address) (f : Family) (p : Nat) (h : inside t) (hp : channels p) :
    grants ⟨.mac,f⟩ t true p = false := by rw [restricted _ _ _ h hp]; rfl

theorem othersExcluded (t : Address) (f : Family) (p : Nat) (h : inside t) (hp : channels p) :
    grants ⟨.outside,f⟩ t true p = false := by rw [restricted _ _ _ h hp]; rfl

theorem nonTCP (s t : Address) (p : Nat) : grants s t false p := by simp [grants]
theorem otherPorts (s t : Address) (tcp : Bool) (p : Nat)
    (h : p ≠ 47461) (k : p ≠ 47462) : grants s t tcp p := by
  have : p ≤ 47460 ∨ 47463 ≤ p := by omega
  rcases this with lo | hi
  · simp [grants,lo]
  · simp [grants,hi]

theorem otherDestinations (s t : Address) (tcp : Bool) (p : Nat)
    (h : inside t = false) : grants s t tcp p := by
  by_cases hp : channels p
  · simp [grants,h,hp]
  · rw [exactPorts] at hp
    exact otherPorts s t tcp p (by omega) (by omega)

def pairs := workers.flatMap fun x => (workers.filter (· != x)).map fun y => (x,y)
theorem directions : pairs.length = 12 ∧ pairs.Nodup := by decide

def checkPair (xy : Node × Node) : Bool :=
  [Family.v4,.v6].all fun f => [Family.v4,.v6].all fun g =>
    [47461,47462].all fun p => grants ⟨xy.1,f⟩ ⟨xy.2,g⟩ true p

theorem allPaths : pairs.all checkPair := by decide
theorem noCapacity (s t : Address) (h : s.node = .w ∨ s.node = .d ∨ t.node = .w ∨ t.node = .d) :
    capacity s t = false := by
  rcases h with a | a | a | a <;> simp [capacity,a]

end Mesh
