import Std
namespace Pace

structure State where
  ctrl : Nat
  data : Nat
  deriving DecidableEq

structure Event where
  tick : Nat
  lane : Nat
  bytes : Nat
  stop : Nat

def deadline := 7200000
def closed : State := ⟨deadline+1, deadline+1⟩

def halt (s : State) (e : Event) : Bool :=
  e.stop != 0 || e.tick >= deadline || s.ctrl > deadline || s.data > deadline
def readyC (s : State) (e : Event) : Bool :=
  e.lane == 0 && 0 < e.bytes && e.bytes <= 1024 && s.ctrl <= e.tick
def readyD (s : State) (e : Event) : Bool :=
  e.lane == 1 && 0 < e.bytes && e.bytes <= 16384 && s.data <= e.tick

inductive Branch where
  | terminal | control | payload | deny
  deriving DecidableEq

def choose (s : State) (e : Event) : Branch :=
  if halt s e then .terminal else if readyC s e then .control
  else if readyD s e then .payload else .deny

def effect (s : State) (e : Event) : Branch → Nat × State
  | .terminal => (2, closed)
  | .control => (1, ⟨e.tick+1,s.data⟩)
  | .payload => (1, ⟨s.ctrl,e.tick+1⟩)
  | .deny => (0,s)

def step (s : State) (e : Event) := effect s e (choose s e)

def guard (s : State) (e : Event) : Branch → Prop
  | .terminal => halt s e = true
  | .control => halt s e = false ∧ readyC s e = true
  | .payload => halt s e = false ∧ readyD s e = true
  | .deny => halt s e = false ∧ readyC s e = false ∧ readyD s e = false

theorem separate (s : State) (e : Event) (h : readyC s e) : readyD s e = false := by
  simp [readyC] at h
  simp [readyD,h.1.1.1]

theorem selected (s : State) (e : Event) (b : Branch) :
    guard s e b ↔ choose s e = b := by
  cases h : halt s e
  · cases c : readyC s e
    · cases d : readyD s e <;> cases b <;> simp [guard,choose,h,c,d]
    · have d := separate s e c
      cases b <;> simp [guard,choose,h,c,d]
  · cases b <;> simp [guard,choose,h]

def clauses : List Branch := [.terminal,.control,.payload,.deny]

theorem exactContract (s : State) (e : Event) (r : Nat × State) :
    (∀ b ∈ clauses, guard s e b → r = effect s e b) ↔ r = step s e := by
  constructor
  · intro h
    exact h (choose s e) (by cases choose s e <;> simp [clauses]) ((selected s e _).mpr rfl)
  · rintro rfl b _ hb
    unfold step
    rw [(selected s e b).mp hb]

theorem revoke (s : State) (e : Event) (h : e.stop ≠ 0) : step s e = (2, closed) := by
  simp [step,choose,halt,h,effect]
theorem expiry (s : State) (e : Event) (h : deadline ≤ e.tick) : step s e = (2, closed) := by
  simp [step,choose,halt,h,effect]
theorem latched (e : Event) : step closed e = (2, closed) := by
  simp [step,choose,halt,closed,effect]
theorem noWrite (s : State) (e : Event) (h : (step s e).1 = 0) : (step s e).2 = s := by
  unfold step at *
  cases eq : choose s e <;> rw [eq] at h <;> simp [effect] at h ⊢
theorem admitted (s : State) (e : Event) (h : (step s e).1 = 1) :
    e.tick < deadline ∧ e.stop = 0 ∧ 0 < e.bytes ∧
    ((e.lane = 0 ∧ e.bytes ≤ 1024 ∧ s.ctrl ≤ e.tick ∧
      (step s e).2 = ⟨e.tick+1,s.data⟩) ∨
     (e.lane = 1 ∧ e.bytes ≤ 16384 ∧ s.data ≤ e.tick ∧
      (step s e).2 = ⟨s.ctrl,e.tick+1⟩)) := by
  unfold step at *
  cases eq : choose s e <;> rw [eq] at h <;> simp [effect] at h ⊢
  all_goals
    have g := (selected s e _).mpr eq
    simp [guard,halt,readyC,readyD] at g
    grind

def credit (s : State) (start z : Nat) :=
  (min z deadline - max start s.ctrl) * 1024 + (min z deadline - max start s.data) * 16384

def charge (s : State) (e : Event) := if (step s e).1 = 1 then e.bytes else 0

theorem spend (s : State) (e : Event) (start z : Nat)
    (lo : start ≤ e.tick) (hi : e.tick < z) :
    charge s e + credit (step s e).2 start z ≤ credit s start z := by
  unfold charge
  split
  · rename_i h
    obtain ⟨time,_,_,a|b⟩ := admitted s e h
    · rw [a.2.2.2]; simp only [credit]; omega
    · rw [b.2.2.2]; simp only [credit]; omega
  · rename_i h
    unfold step at *
    cases eq : choose s e <;> rw [eq] at h <;> simp [effect] at h ⊢
    simp only [credit, closed]
    omega

def total (s : State) : List Event → Nat
  | [] => 0
  | e::es => charge s e + total (step s e).2 es

theorem cumulative (s : State) (es : List Event) (start z : Nat)
    (h : ∀ e ∈ es, start ≤ e.tick ∧ e.tick < z) :
    total s es ≤ credit s start z := by
  induction es generalizing s with
  | nil => simp [total]
  | cons e es ih =>
    have t := h e (by simp)
    have a := spend s e start z t.1 t.2
    have b := ih (step s e).2 (fun u hu => h u (by simp [hu]))
    rw [total]
    omega

theorem rolling (s : State) (es : List Event) (start : Nat)
    (h : ∀ e ∈ es, start ≤ e.tick ∧ e.tick < start+1001) :
    total s es ≤ 17425408 ∧ total s es ≤ 20971520 := by
  have t := cumulative s es start (start+1001) h
  simp only [credit] at t
  omega

theorem reachable : step ⟨0,0⟩ ⟨0,1,16384,0⟩ = (1,⟨0,1⟩) := by decide
end Pace
