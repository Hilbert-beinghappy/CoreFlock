namespace Site
structure Record where
  host : Nat
  root : Nat
  engine : Nat
  instanceId : Nat
  epoch : Nat
  seenHost : Nat
  seenRoot : Nat
  seenEngine : Nat
  seenInstance : Nat
  seenEpoch : Nat
  live : Nat
  trusted : Nat

def current (r : Record) : Prop :=
  r.host ≠ 0 ∧ r.root ≠ 0 ∧ r.engine ≠ 0 ∧ r.instanceId ≠ 0 ∧ r.epoch ≠ 0 ∧
  r.seenHost = r.host ∧ r.seenRoot = r.root ∧ r.seenEngine = r.engine ∧
  r.seenInstance = r.instanceId ∧ r.seenEpoch = r.epoch ∧ r.live = 1 ∧ r.trusted = 1

def valid (a b : Record) : Prop :=
  current a ∧ current b ∧ a.host ≠ b.host ∧ a.root ≠ b.root ∧
  a.engine ≠ b.engine ∧ a.instanceId ≠ b.instanceId

instance (r : Record) : Decidable (current r) := by unfold current; infer_instance
instance (a b : Record) : Decidable (valid a b) := by unfold valid; infer_instance

def check (a b : Record) : Nat := if valid a b then 1 else 0

theorem allow (a b : Record) : check a b = 1 ↔ valid a b := by simp [check]
theorem deny (a b : Record) : check a b = 0 ↔ ¬valid a b := by simp [check]
theorem symmetric (a b : Record) : check a b = check b a := by
  unfold check valid
  split <;> split <;> simp_all <;> grind
theorem sameHost (a b : Record) (h : a.host = b.host) : check a b = 0 := by
  simp [check,valid,h]
theorem sameRoot (a b : Record) (h : a.root = b.root) : check a b = 0 := by
  simp [check,valid,h]
theorem aliasEngine (a b : Record) (h : a.engine = b.engine) : check a b = 0 := by
  simp [check,valid,h]
theorem stale (a b : Record) (h : a.seenEpoch ≠ a.epoch) : check a b = 0 := by
  simp [check,valid,current,h]
theorem offline (a b : Record) (h : b.live ≠ 1) : check a b = 0 := by
  simp [check,valid,current,h]
def good (i : Nat) : Record := ⟨i,i,i,i,1,i,i,i,i,1,1,1⟩
theorem witness : check (good 1) (good 2) = 1 := by decide
end Site
