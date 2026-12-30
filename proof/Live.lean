import Duplex
import Resident
namespace Live
open Session Duplex

def bind (hello exchange guardOk : Bool) :=
  Resident.consume 1 1 1 1 (if hello && exchange then 1 else 0) guardOk

theorem idle (h x g : Bool) : bind h x g = 2 ↔ h ∧ x ∧ g := by
  cases h <;> cases x <;> cases g <;> decide

theorem stopped (h x g : Bool) : bind h x g = 0 ∨ bind h x g = 2 := by
  cases h <;> cases x <;> cases g <;> decide

theorem evidence (a : Authority) (k peer : Nat) (c d : Hello.Record)
    (x y : Ping) (g : Bool)
    (ok : bind (handshake a k c d) (matchesPair a.key.generation 1 peer x y) g = 2) :
    g ∧ c = send (flip a) k 1 ∧ d = send (flip a) k 2 ∧
    x = ⟨a.key.generation,1,peer,1⟩ ∧ y = ⟨a.key.generation,1,peer,2⟩ := by
  obtain ⟨h,e,l⟩ := (idle _ _ _).mp ok
  obtain ⟨hc,hd⟩ := Duplex.exact _ _ _ _ h
  obtain ⟨_,_,_,_,hx,hy⟩ := valid _ _ _ _ _ e
  exact ⟨l,hc,hd,hx,hy⟩

theorem lost (h x : Bool) : bind h x false = 0 := by apply Resident.withdrawn
end Live
