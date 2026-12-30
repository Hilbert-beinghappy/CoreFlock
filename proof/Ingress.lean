import Std
namespace Ingress

inductive Device where
  | initiator | worker | other
  deriving DecidableEq

inductive Family where
  | v4 | v6
  deriving DecidableEq

structure Address where
  device : Device
  family : Family
  deriving DecidableEq

inductive Protocol where
  | tcp | udp | icmp
  deriving DecidableEq

def member (x : Address) (d : Device) : Bool :=
  x == ⟨d,.v4⟩ || x == ⟨d,.v6⟩

def service (p : Nat) := decide (47461 ≤ p ∧ p ≤ 47462)

def grants (src dst : Address) (proto : Protocol) (p : Nat) : Bool :=
  (decide (p ≤ 47460) || decide (47463 ≤ p) || proto != .tcp) ||
  (service p && !member dst .worker) ||
  (service p && member src .initiator && member dst .worker)

theorem dualStack (x : Address) (d : Device) :
    member x d = true ↔ x.device = d := by
  cases x with
  | mk a f => cases f <;> simp [member]

theorem ports (p : Nat) : service p = true ↔ p = 47461 ∨ p = 47462 := by
  simp only [service, decide_eq_true_eq]
  omega

theorem paired (s d : Address) (p : Nat) (h : d.device = .worker)
    (hp : p = 47461 ∨ p = 47462) :
    grants s d .tcp p = true ↔ s.device = .initiator := by
  have a : ¬ p ≤ 47460 := by omega
  have b : ¬ 47463 ≤ p := by omega
  simp [grants,a,b,(ports p).mpr hp,(dualStack d _).mpr h,dualStack]

theorem unrelated (s d : Address) (proto : Protocol) (p : Nat)
    (h : d.device ≠ .worker) : grants s d proto p = true := by
  have m : member d .worker = false := by
    simp [Bool.eq_false_iff,dualStack,h]
  by_cases hp : p = 47461 ∨ p = 47462
  · simp [grants,m,(ports p).mpr hp]
  · have : p ≤ 47460 ∨ 47463 ≤ p := by omega
    rcases this with lo | hi
    · simp [grants,lo]
    · simp [grants,hi]

theorem otherPort (s d : Address) (proto : Protocol) (p : Nat)
    (h : p ≠ 47461) (k : p ≠ 47462) : grants s d proto p = true := by
  have : p ≤ 47460 ∨ 47463 ≤ p := by omega
  rcases this with lo | hi
  · simp [grants,lo]
  · simp [grants,hi]

theorem udp (s d : Address) (p : Nat) : grants s d .udp p = true := by simp [grants]
theorem icmp (s d : Address) (p : Nat) : grants s d .icmp p = true := by simp [grants]
theorem permitted : grants ⟨.initiator,.v4⟩ ⟨.worker,.v4⟩ .tcp 47461 = true := by decide
theorem blocked : grants ⟨.other,.v6⟩ ⟨.worker,.v6⟩ .tcp 47462 = false := by decide

end Ingress
