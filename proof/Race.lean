import Std
namespace Race

-- Only the successful path of the deliberate TSan control.
inductive Event where
  | spawn | parentWrite | childWrite | joined
  deriving DecidableEq

open Event
inductive Edge : Event → Event → Prop where
  | left : Edge spawn parentWrite
  | right : Edge spawn childWrite
  | finishLeft : Edge parentWrite joined
  | finishRight : Edge childWrite joined

inductive Before : Event → Event → Prop where
  | direct {a b} : Edge a b → Before a b
  | chain {a b c} : Before a b → Before b c → Before a c

def rank : Event → Nat
  | spawn => 1
  | parentWrite | childWrite => 2
  | joined => 3

theorem strict {a b} (h : Before a b) : rank a < rank b := by
  induction h with
  | direct e => cases e <;> decide
  | chain _ _ h₁ h₂ => exact Nat.lt_trans h₁ h₂

theorem unordered : ¬Before parentWrite childWrite ∧ ¬Before childWrite parentWrite := by
  constructor <;> intro h <;> exact (Nat.lt_irrefl 2) (strict h)

theorem started : Before spawn childWrite ∧ Before spawn parentWrite :=
  ⟨.direct .right,.direct .left⟩

theorem finished : Before parentWrite joined ∧ Before childWrite joined :=
  ⟨.direct .finishLeft,.direct .finishRight⟩
-- Each writer traverses the same 64 elements in opposite orders.
-- Project the graph to one location. Program order within each writer
-- adds no cross-thread edges between creation and join.
-- A relaxed signal is not a synchronizes-with edge.
def reverseIndex (i : Nat) := 63 - i

theorem within (i : Nat) (h : i < 64) : reverseIndex i < 64 ∧
    reverseIndex (reverseIndex i) = i := by
  unfold reverseIndex
  omega

theorem conflict (i : Nat) (h : i < 64) :
    ∃ j < 64, reverseIndex j = i ∧ ¬Before parentWrite childWrite ∧
      ¬Before childWrite parentWrite :=
  ⟨reverseIndex i,(within i h).1,(within i h).2,unordered⟩
end Race
