import Hello
import Pair
import Octets

namespace Session

structure Authority where
  key : Pair.Binding
  policy : Nat
  deriving DecidableEq

def flip (a : Authority) : Authority :=
  let k := a.key
  ⟨⟨k.peer,k.here,k.job,k.attempt,k.remote,k.boot,k.generation⟩,a.policy⟩

def expect (a : Authority) (phase lane : Nat) : Hello.Expected :=
  let k := a.key
  ⟨phase,lane,k.here,k.peer,k.job,k.attempt,k.boot,k.remote,k.generation,a.policy⟩

def send (a : Authority) (phase lane : Nat) : Hello.Record :=
  let k := a.key
  ⟨1,7,phase,lane,k.here,k.peer,k.job,k.attempt,k.boot,k.remote,k.generation,a.policy⟩

def words (m : Hello.Record) : List Nat :=
  [m.version,m.features,m.kind,m.lane,m.sender,m.receiver,m.job,m.attempt,
   m.senderBoot,m.receiverBoot,m.binding,m.policy]

def wire (m : Hello.Record) := (words m).map Octets.encode

def receive (a : Authority) (phase lane : Nat) (m : Hello.Record) :=
  Hello.allow ⟨expect a phase lane,m⟩

def authorize (v : Pair.View) (policy phase : Nat) (ctrl data : Hello.Record) :=
  Pair.allow v && receive ⟨v.key,policy⟩ phase 1 ctrl &&
    receive ⟨v.key,policy⟩ phase 2 data

theorem involution (a : Authority) : flip (flip a) = a := by rfl

theorem orientation (a : Authority) (p l : Nat) :
    send (flip a) p l = Hello.incoming (expect a p l) := by rfl

theorem size (m : Hello.Record) : (wire m).length * 4 = 48 := by
  exact Octets.recordSize _ rfl

theorem decode (m : Hello.Record) : (wire m).map Octets.decode = words m :=
  Octets.recordRoundTrip _

theorem unique (m n : Hello.Record) (h : wire m = wire n) : m = n := by
  have eq := congrArg (List.map Octets.decode) h
  rw [decode,decode] at eq
  cases m
  cases n
  simpa [words] using eq

theorem recover (a : Authority) (p l : Nat) (m : Hello.Record) (h : receive a p l m) :
    m = send (flip a) p l := (Hello.exact _ |>.mp h).2

theorem agreement (a b : Authority) (p l q r : Nat) (h : receive a p l (send b q r)) :
    b = flip a ∧ q = p ∧ r = l := by
  have eq := recover a p l _ h
  have same := congrArg (fun m : Hello.Record =>
    Authority.mk ⟨m.sender,m.receiver,m.job,m.attempt,m.senderBoot,m.receiverBoot,m.binding⟩ m.policy) eq
  exact ⟨same,congrArg Hello.Record.kind eq,congrArg Hello.Record.lane eq⟩

theorem twoWay (a b : Authority) (l : Nat)
    (first : receive b 1 l (send a 1 l)) (reply : receive a 2 l (send b 2 l)) :
    a = flip b ∧ b = flip a :=
  ⟨(agreement _ _ _ _ _ _ first).1,(agreement _ _ _ _ _ _ reply).1⟩

theorem both (v : Pair.View) (policy phase : Nat) (c d : Hello.Record)
    (h : authorize v policy phase c d) :
    Pair.ready v ∧ c = send (flip ⟨v.key,policy⟩) phase 1 ∧
      d = send (flip ⟨v.key,policy⟩) phase 2 := by
  simp only [authorize,Bool.and_eq_true] at h
  exact ⟨(Pair.refinement _).mp h.1.1,recover _ _ _ _ h.1.2,recover _ _ _ _ h.2⟩

theorem different (v : Pair.View) (policy phase : Nat) (c d : Hello.Record)
    (h : authorize v policy phase c d) : wire c ≠ wire d := by
  obtain ⟨_,hc,hd⟩ := both _ _ _ _ _ h
  intro eq
  have lanes := congrArg Hello.Record.lane (unique _ _ eq)
  simp [hc,hd,send] at lanes

theorem denied (v : Pair.View) (policy phase : Nat) (c d : Hello.Record)
    (h : Pair.allow v = false) : authorize v policy phase c d = false := by simp [authorize,h]

def peer := flip ⟨Pair.witness.key,7⟩
def check (k : Nat) := authorize Pair.witness 7 2 (send peer 2 1) (send peer k 2)
theorem success : check 2 = true := by decide
theorem noReplay : check 1 = false := by decide
end Session
