import Std
namespace Hello

structure Expected where
  kind : Nat
  lane : Nat
  here : Nat
  peer : Nat
  job : Nat
  attempt : Nat
  boot : Nat
  remote : Nat
  binding : Nat
  policy : Nat

structure Record where
  version : Nat
  features : Nat
  kind : Nat
  lane : Nat
  sender : Nat
  receiver : Nat
  job : Nat
  attempt : Nat
  senderBoot : Nat
  receiverBoot : Nat
  binding : Nat
  policy : Nat
  deriving DecidableEq

structure View where
  localState : Expected
  msg : Record

def incoming (e : Expected) : Record :=
  ⟨1,7,e.kind,e.lane,e.peer,e.here,e.job,e.attempt,e.remote,e.boot,e.binding,e.policy⟩

def valid (e : Expected) : Prop :=
  (e.kind = 1 ∨ e.kind = 2) ∧ (e.lane = 1 ∨ e.lane = 2) ∧
  ((e.here = 1 ∧ e.peer = 2) ∨ (e.here = 2 ∧ e.peer = 1)) ∧
  0 < e.job ∧ 0 < e.attempt ∧ 0 < e.boot ∧ 0 < e.remote ∧ 0 < e.binding ∧ 0 < e.policy

def enabled (e : Expected) : Bool :=
  0 < e.kind && e.kind ≤ 2 && 0 < e.lane && e.lane ≤ 2 &&
  0 < e.here && e.here ≤ 2 && 0 < e.peer && e.peer ≤ 2 && e.here != e.peer &&
  e.job != 0 && e.attempt != 0 && e.boot != 0 && e.remote != 0 && e.binding != 0 && e.policy != 0

def allow (v : View) := enabled v.localState && decide (v.msg = incoming v.localState)

theorem bounds (e : Expected) : enabled e = true ↔ valid e := by
  simp [enabled,valid]
  omega

theorem exact (v : View) :
    allow v = true ↔ valid v.localState ∧ v.msg = incoming v.localState := by
  simp [allow,bounds]

theorem refuse (v : View) (h : v.msg ≠ incoming v.localState) : allow v = false := by
  simp [allow,h]

theorem phase (v : View) (h : allow v) :
    v.msg.kind = v.localState.kind ∧ v.msg.lane = v.localState.lane := by
  rw [((exact v).mp h).2]; exact ⟨rfl,rfl⟩

theorem negotiated (v : View) (h : allow v) :
    v.msg.version = 1 ∧ v.msg.features = 7 := by
  rw [((exact v).mp h).2]; exact ⟨rfl,rfl⟩

theorem oriented (v : View) (h : allow v) :
    v.msg.sender = v.localState.peer ∧ v.msg.receiver = v.localState.here ∧
    v.msg.senderBoot = v.localState.remote ∧ v.msg.receiverBoot = v.localState.boot := by
  rw [((exact v).mp h).2]; exact ⟨rfl,rfl,rfl,rfl⟩

theorem current (v : View) (h : allow v) :
    v.msg.job = v.localState.job ∧ v.msg.attempt = v.localState.attempt ∧
    v.msg.binding = v.localState.binding ∧ v.msg.policy = v.localState.policy := by
  rw [((exact v).mp h).2]; exact ⟨rfl,rfl,rfl,rfl⟩

theorem stale (v : View) (h : v.msg.binding ≠ v.localState.binding ∨
    v.msg.policy ≠ v.localState.policy ∨ v.msg.attempt ≠ v.localState.attempt) :
    allow v = false := by
  cases g : allow v
  · rfl
  · have := current v g
    omega

def witness : View :=
  let e : Expected := ⟨1,1,1,2,11,3,4,5,6,7⟩
  ⟨e,incoming e⟩

theorem positive : allow witness = true := by decide
theorem noReflection : allow {witness with msg := {witness.msg with sender := 1}} = false := by decide
end Hello
