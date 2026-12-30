import Std
namespace Preflight

def slot := 2097152
def stable := 384 * slot
def exchange := 8 * slot
def pinned := stable + exchange
def transport := 33554432
def control := 33554432
def other := 50331648
def reserve := 134217728
def cap := 1073741824

structure Limits where
  memory : Nat := cap
  combined : Nat := cap
  swap : Nat := 0
  ancestor : Nat := cap
  soft : Nat := pinned
  hard : Nat := pinned
  prior : Nat := 0
  extra : Nat := 0
  io : Nat := 0
  directory : Nat := 0
  process : Nat := 0
  grouped : Bool := true

def localOK (l : Limits) : Bool :=
  l.memory == cap && l.combined == cap && l.swap == 0 && l.ancestor >= cap &&
  l.soft >= pinned + l.prior + l.extra && l.hard >= l.soft &&
  l.extra <= l.io && l.io <= transport && l.directory <= control && l.process <= other && l.grouped

structure Evidence where
  paired : Bool := false
  restricted : Bool := false
  ctrl : Bool := false
  data : Bool := false
  current : Bool := false
  revocable : Bool := false
  maps : Bool := false
  accounted : Bool := false

def dispatchOK (l : Limits) (e : Evidence) :=
  localOK l && e.paired && e.restricted && e.ctrl && e.data && e.current &&
  e.revocable && e.maps && e.accounted

theorem partition : pinned + transport + control + other + reserve = cap := by decide
theorem minimum : pinned = 822083584 := by decide
theorem logical : 2 * stable = 1610612736 := by decide
theorem disjoint (i j : Nat) (h : i < j) :
    (i+1)*slot ≤ j*slot := Nat.mul_le_mul_right _ h
theorem lastByte (i : Nat) (h : i < 392) :
    (i+1)*slot ≤ pinned := by
  change (i+1)*2097152 ≤ 822083584
  omega

theorem headroom (l : Limits) (h : localOK l) :
    pinned + l.io + l.directory + l.process + reserve ≤ cap := by
  simp [localOK] at h
  have := partition
  omega

theorem lockBoth (l : Limits) (h : localOK l) :
    pinned + l.prior + l.extra ≤ l.soft ∧ pinned + l.prior + l.extra ≤ l.hard := by
  simp [localOK] at h
  omega

theorem noSwap (l : Limits) (h : localOK l) :
    l.swap = 0 ∧ l.memory = cap ∧ l.combined = cap := by
  simp [localOK] at h
  omega

theorem offline (l : Limits) : dispatchOK l {} = false := by simp [dispatchOK]
theorem controlOnly (l : Limits) (e : Evidence) (h : e.data = false) :
    dispatchOK l e = false := by simp [dispatchOK,h]
theorem dataOnly (l : Limits) (e : Evidence) (h : e.ctrl = false) :
    dispatchOK l e = false := by simp [dispatchOK,h]
theorem oldAttempt (l : Limits) (e : Evidence) (h : e.current = false) :
    dispatchOK l e = false := by simp [dispatchOK,h]
theorem extraPeer (l : Limits) (e : Evidence) (h : e.restricted = false) :
    dispatchOK l e = false := by simp [dispatchOK,h]
theorem missingMap (l : Limits) (e : Evidence) (h : e.maps = false) :
    dispatchOK l e = false := by simp [dispatchOK,h]
theorem pageShort : localOK {soft := pinned - 4096} = false := by decide
theorem byteShort : localOK {soft := pinned - 1} = false := by decide
theorem helperOver : localOK {process := other+1} = false := by decide
theorem helperOutside : localOK {grouped := false} = false := by decide
theorem swapOn : localOK {swap := 1} = false := by decide
theorem priorCharge : localOK {prior := 1} = false := by decide
theorem exactBudget : dispatchOK {io := transport, directory := control, process := other}
    ⟨true,true,true,true,true,true,true,true⟩ = true := by decide

end Preflight
