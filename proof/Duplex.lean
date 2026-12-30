import RecordInput
namespace Duplex
open Session RecordInput

def handshake (a : Authority) (k : Nat) (c d : Hello.Record) :=
  receive a k 1 c && receive a k 2 d

theorem exact (a : Authority) (k : Nat) (c d : Hello.Record) (h : handshake a k c d) :
    c = send (flip a) k 1 ∧ d = send (flip a) k 2 := by
  simp only [handshake,Bool.and_eq_true] at h
  exact ⟨recover _ _ _ _ h.1,recover _ _ _ _ h.2⟩

structure Ping where
  generation : Nat
  seq : Nat
  sender : Nat
  lane : Nat
  deriving DecidableEq

def matchesPair (g n s : Nat) (c d : Ping) : Bool :=
  decide (0 < g ∧ 1 ≤ n ∧ n ≤ 200 ∧ (s = 1 ∨ s = 2) ∧
          c = ⟨g,n,s,1⟩ ∧ d = ⟨g,n,s,2⟩)

theorem valid (g n s : Nat) (c d : Ping) (h : matchesPair g n s c d) :
    0 < g ∧ 1 ≤ n ∧ n ≤ 200 ∧ (s = 1 ∨ s = 2) ∧
    c = ⟨g,n,s,1⟩ ∧ d = ⟨g,n,s,2⟩ := by simpa [matchesPair] using h

theorem noReplay (g n s : Nat) (c d : Ping) (h : matchesPair g n s c d) :
    matchesPair g (n+1) s c d = false := by
  obtain ⟨_,_,_,_,rfl,rfl⟩ := valid _ _ _ _ _ h
  simp [matchesPair]

theorem noSwap (g n s : Nat) (c d : Ping) (h : matchesPair g n s c d) :
    matchesPair g n s d c = false := by
  obtain ⟨_,_,_,_,rfl,rfl⟩ := valid _ _ _ _ _ h
  simp [matchesPair]

def examplePair (g n s : Nat) := matchesPair g n s ⟨g,n,s,1⟩ ⟨g,n,s,2⟩
theorem first : examplePair 1 1 2 = true := by decide
theorem last : examplePair 4294967295 200 1 = true := by decide
theorem cutoff : examplePair 1 201 2 = false := by decide
end Duplex
