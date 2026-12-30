import Std
namespace Pair

structure Binding where
  here : Nat
  peer : Nat
  job : Nat
  attempt : Nat
  boot : Nat
  remote : Nat
  generation : Nat
  deriving DecidableEq

structure Lane where
  key : Binding
  lane : Nat
  ref : Nat
  flags : Nat

structure View where
  key : Binding
  tick : Nat
  expiry : Nat
  stop : Nat
  ctrl : Lane
  data : Lane

def active (v : View) : Prop :=
  ((v.key.here = 1 ∧ v.key.peer = 2) ∨ (v.key.here = 2 ∧ v.key.peer = 1)) ∧
  0 < v.key.job ∧ 0 < v.key.attempt ∧ 0 < v.key.boot ∧ 0 < v.key.remote ∧
  0 < v.key.generation ∧ v.stop = 0 ∧ v.tick < v.expiry ∧ v.expiry ≤ 7200000

def bound (k : Binding) (l : Lane) (n : Nat) : Prop :=
  l.key = k ∧ l.lane = n ∧ 0 < l.ref ∧ l.flags = 31

def ready (v : View) : Prop :=
  active v ∧ bound v.key v.ctrl 1 ∧ bound v.key v.data 2 ∧ v.ctrl.ref ≠ v.data.ref

def laneOK (k : Binding) (l : Lane) (n : Nat) : Bool :=
  decide (l.key = k) && l.lane == n && l.ref != 0 && l.flags == 31

def allow (v : View) : Bool :=
  ((v.key.here == 1 && v.key.peer == 2) || (v.key.here == 2 && v.key.peer == 1)) &&
  v.key.job != 0 && v.key.attempt != 0 && v.key.boot != 0 && v.key.remote != 0 &&
  v.key.generation != 0 && v.stop == 0 && v.tick < v.expiry && v.expiry <= 7200000 &&
  laneOK v.key v.ctrl 1 && laneOK v.key v.data 2 && v.ctrl.ref != v.data.ref

theorem roleBounds (a b : Nat) :
    ((a = 1 ∧ b = 2) ∨ (a = 2 ∧ b = 1)) ↔
    (0 < a ∧ a ≤ 2 ∧ 0 < b ∧ b ≤ 2 ∧ a ≠ b) := by omega

theorem exactLane (k : Binding) (l : Lane) (n : Nat) :
    laneOK k l n = true ↔ bound k l n := by
  simp [laneOK,bound,Nat.pos_iff_ne_zero,and_assoc]

theorem refinement (v : View) : allow v = true ↔ ready v := by
  simp [allow,ready,active,exactLane,Nat.pos_iff_ne_zero,and_assoc]

theorem refusal (v : View) : allow v = false ↔ ¬ready v := by
  rw [← refinement]; simp

theorem twoWorkers (v : View) (h : allow v) :
    (v.key.here = 1 ∧ v.key.peer = 2) ∨ (v.key.here = 2 ∧ v.key.peer = 1) :=
  ((refinement v).mp h).1.1

theorem uniqueStreams (v : View) (h : allow v) :
    v.ctrl.ref ≠ v.data.ref ∧ v.ctrl.lane = 1 ∧ v.data.lane = 2 := by
  obtain ⟨_,c,d,r⟩ := (refinement v).mp h
  exact ⟨r,c.2.1,d.2.1⟩

theorem current (v : View) (h : allow v) :
    v.ctrl.key = v.key ∧ v.data.key = v.key ∧ v.ctrl.key = v.data.key := by
  obtain ⟨_,c,d,_⟩ := (refinement v).mp h
  exact ⟨c.1,d.1,c.1.trans d.1.symm⟩

theorem stale (v : View) (h : v.ctrl.key ≠ v.key ∨ v.data.key ≠ v.key) :
    allow v = false := by
  apply (refusal v).mpr
  rintro ⟨_,c,d,_⟩
  exact h.elim (fun x => x c.1) (fun x => x d.1)

theorem bothLive (v : View) (h : allow v) :
    v.ctrl.flags = 31 ∧ v.data.flags = 31 := by
  obtain ⟨_,c,d,_⟩ := (refinement v).mp h
  exact ⟨c.2.2.2,d.2.2.2⟩

theorem noHalf (v : View) (h : v.data.flags ≠ 31 ∨ v.ctrl.flags ≠ 31) : allow v = false := by
  cases g : allow v
  · rfl
  · have a := bothLive v g
    omega

theorem revocation (v : View) (h : v.stop ≠ 0 ∨ v.expiry ≤ v.tick ∨ 7200000 ≤ v.tick) :
    allow v = false := by
  apply (refusal v).mpr
  rintro ⟨a,_⟩
  unfold active at a
  omega

def witness : View :=
  let b : Binding := ⟨1,2,11,3,4,5,6⟩
  ⟨b,0,7200000,0,⟨b,1,20,31⟩,⟨b,2,21,31⟩⟩

theorem positive : allow witness = true := by decide
theorem expired : allow {witness with tick := 7200000} = false := by decide
end Pair
