import Replica
import Window
import Progress
import Touch
import Mapping
import Decision
import Lane
import ObjectTrial
import Pace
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

namespace Deadline
def remaining (start now budget : Nat) : Nat :=
  if start ≤ now ∧ now - start < budget then budget - (now - start) else 0

theorem exact (s n b : Nat) :
    0 < remaining s n b ↔ s ≤ n ∧ n < s + b := by
  unfold remaining
  split <;> omega

theorem noExtension (s n m b : Nat) (a : s ≤ n) (h : n ≤ m) :
    remaining s m b ≤ remaining s n b := by
  unfold remaining
  split <;> split <;> omega

theorem boundary (s b : Nat) : remaining s (s+b) b = 0 := by
  simp [remaining]

theorem reversal (s n b : Nat) (h : n < s) : remaining s n b = 0 := by
  simp [remaining,Nat.not_le.mpr h]
end Deadline

namespace Meter
def permit (s : Pace.State) (start prev now lane bytes : Nat) :=
  if now < prev ∨ now < start ∨ now - start ≥ 7200000 then (2,Pace.closed)
  else Pace.step s ⟨now-start,lane,bytes,0⟩

theorem ordered (s : Pace.State) (a p n l b : Nat) (h : (permit s a p n l b).1 = 1) :
    a ≤ n ∧ p ≤ n ∧ n - a < 7200000 ∧ 0 < b ∧
    ((l = 0 ∧ b ≤ 1024) ∨ (l = 1 ∧ b ≤ 16384)) := by
  unfold permit at h
  split at h
  · contradiction
  · have t := Pace.admitted _ _ h
    simp only at t
    omega

theorem closed (a p n l b : Nat) :
    permit Pace.closed a p n l b = (2,Pace.closed) := by
  unfold permit
  split
  · rfl
  · apply Pace.latched

theorem regression (s : Pace.State) (a p n l b : Nat) (h : n < p) :
    permit s a p n l b = (2,Pace.closed) := by simp [permit,h]

def exampleRun := [(5,0,48),(5,1,48),(5,1,16),(6,1,16),(5,0,16),(7,1,16)].foldl
  (fun (v : Pace.State × Nat × List Nat) (n,l,b) =>
    let r := permit v.1 5 v.2.1 n l b
    (r.2,n,v.2.2 ++ [r.1])) (⟨0,0⟩,5,[])
theorem sample : exampleRun.2.2 = [1,1,0,1,2,2] := by decide
end Meter

namespace Adjacent
def group (n : Nat) := if 2 ≤ n ∧ n < 200 then [n,n+1] else [n]
def starts (n : Nat) := n = 1 ∨ n = 2

theorem ordered (n : Nat) (h : 1 ≤ n ∧ n ≤ 200) :
    (group n = [n] ∧ (n = 1 ∨ n = 200)) ∨
    (group n = [n,n+1] ∧ 2 ≤ n ∧ n+1 ≤ 200 ∧ n%2 ≠ (n+1)%2) := by
  unfold group
  split
  · right
    exact ⟨rfl,by omega⟩
  · left
    exact ⟨rfl,by omega⟩

theorem request (n : Nat) (h : 1 ≤ n ∧ n ≤ 200) :
    (¬starts n) ↔ group (n-1) = [n-1,n] := by
  unfold starts group
  split <;> simp <;> omega

theorem width (n : Nat) : (group n).length * 16 ≤ 32 := by
  unfold group
  split <;> simp
end Adjacent

namespace StreamWindow

def budget (sustained : Bool) : Nat := if sustained then 30000 else 10000

theorem bounded (b : Bool) : 0 < budget b ∧ budget b ≤ 30000 := by
  cases b <;> decide

theorem absolute (s n : Nat) (b : Bool)
    (h : Deadline.remaining s n (budget b) > 0) :
    s ≤ n ∧ n - s < 30000 := by
  have e := (Deadline.exact s n (budget b)).mp h
  have a := bounded b
  omega

theorem cutoff (s : Nat) (b : Bool) :
    Deadline.remaining s (s + budget b) (budget b) = 0 := Deadline.boundary _ _
end StreamWindow

namespace Pressure

def renewal (last now seq observed full live revoked : Nat) :=
  if last ≤ now ∧ now - last < 30000 ∧ 1 ≤ seq ∧ seq ≤ 24 ∧ observed = seq ∧
      full = 1 ∧ live = 1 ∧ revoked = 0 then seq else 0

theorem accepted (l n s o f g r : Nat) (h : renewal l n s o f g r ≠ 0) :
    l ≤ n ∧ n < l + 30000 ∧ 1 ≤ s ∧ s ≤ 24 ∧ o = s ∧ f = 1 ∧ g = 1 ∧ r = 0 := by
  unfold renewal at h
  split at h <;> omega

theorem stop (l n s o f g : Nat) : renewal l n s o f g 1 = 0 := by simp [renewal]

theorem expired (l n s : Nat) (h : l + 30000 ≤ n) :
    renewal l n s s 1 1 0 = 0 := by
  unfold renewal
  split <;> omega

theorem duration : 13 * 5000 > 2 * 30000 := by decide
theorem held (a b : Nat) (h : a + 65000 ≤ b) : b - a > 2 * 30000 := by omega
theorem maximum : 24 * 5000 < 360000 := by decide
end Pressure

namespace Supervisor

def ticket (pairId event : Nat) : Nat :=
  if 1 ≤ pairId ∧ pairId ≤ 96 ∧ 2 ≤ event ∧ event ≤ 5
  then 4 * (pairId - 1) + event else 0

theorem bounded (i e : Nat) (h : ticket i e ≠ 0) :
    2 ≤ ticket i e ∧ ticket i e ≤ 385 ∧ 1 ≤ i ∧ i ≤ 96 ∧ 2 ≤ e ∧ e ≤ 5 := by
  unfold ticket at *
  split at h
  · rename_i a
    rw [ite_eq_left a]
    omega
  · contradiction

theorem unique (i e j f : Nat) (h : ticket i e ≠ 0) (a : ticket i e = ticket j f) :
    i = j ∧ e = f := by
  have p := bounded _ _ h
  have q := bounded j f (by omega)
  unfold ticket at a
  split at a <;> split at a <;> omega

def consume (i e j f : Nat) (g : Bool) :=
  Resident.consume e (ticket i e) (ticket j f) f 1 g

theorem guarded (i e j f : Nat) (g : Bool) (h : consume i e j f g ≠ 0) :
    g = true ∧ i = j ∧ e = f := by
  have a := Resident.authorized _ _ _ _ _ _ h
  exact ⟨a.1,unique _ _ _ _ a.2.1 a.2.2.1.symm⟩

theorem cycle (i : Nat) (a : 1 ≤ i) (b : i ≤ 96) :
    [2,3,4,5].map (fun e => consume i e i e true) = [3,4,5,2] := by
  have pos (e : Nat) (x : 2 ≤ e) (y : e ≤ 5) : ticket i e ≠ 0 := by
    unfold ticket
    split <;> omega
  simp [consume,Resident.consume,Service.step,pos 2 (by decide) (by decide),
    pos 3 (by decide) (by decide),pos 4 (by decide) (by decide),pos 5 (by decide) (by decide)]
end Supervisor

namespace PollWait
def stop : Nat := 18446744073709551615
def add (total first last : Nat) : Nat :=
  if first ≤ last ∧ total + (last-first) < stop then total + (last-first) else stop

theorem accepted (t a b : Nat) : add t a b < stop ↔ a ≤ b ∧ t + (b-a) < stop := by
  unfold add
  split <;> omega

theorem exact (t a b : Nat) (h : add t a b < stop) : add t a b + a = t + b := by
  have := (accepted t a b).mp h
  unfold add
  split <;> omega

theorem latched (a b : Nat) : add stop a b = stop := by
  unfold add
  split <;> omega

theorem splitInterval (t a b c : Nat) (h : a ≤ b) (k : b ≤ c) :
    add (add t a b) b c = add t a c := by
  unfold add
  split <;> split <;> split <;> omega
end PollWait

namespace Peak
def classify (cap swap before current high : Nat) : Nat :=
  if cap = 268435456 ∧ swap = 0 ∧ 0 < before ∧ before ≤ high ∧
      0 < current ∧ current ≤ high ∧ high ≤ cap then
    if before < high then 2 else 1
  else 0

theorem growth (c s b n h : Nat) : classify c s b n h = 2 ↔
    c = 268435456 ∧ s = 0 ∧ 0 < b ∧ b < h ∧ 0 < n ∧ n ≤ h ∧ h ≤ c := by
  unfold classify
  split
  · split <;> omega
  · omega

theorem unchanged (c s b n h : Nat) : classify c s b n h = 1 ↔
    c = 268435456 ∧ s = 0 ∧ 0 < b ∧ b = h ∧ 0 < n ∧ n ≤ h ∧ h ≤ c := by
  unfold classify
  split
  · split <;> omega
  · omega

theorem closed (c s b n h : Nat) (bad : h > c ∨ b > h ∨ n > h ∨ s ≠ 0) :
    classify c s b n h = 0 := by
  unfold classify
  split <;> omega
end Peak

namespace TransferBytes
def reconciled (count data ack : Nat) : Prop :=
  count ≤ 32 ∧ data = count * 2103296 ∧ ack = count * 16
instance (n d a : Nat) : Decidable (reconciled n d a) := by unfold reconciled; infer_instance

theorem splitBytes (n data ack : Nat) (h : reconciled n data ack) :
    data + ack = n * 2097152 + n * 128 * 48 + n * 16 := by
  unfold reconciled at h
  omega

theorem unique (n m d a : Nat) (h : reconciled n d a) (k : reconciled m d a) : n = m := by
  unfold reconciled at *
  omega

theorem bound (n d a : Nat) (h : reconciled n d a) : d + a ≤ 67305984 := by
  unfold reconciled at h
  omega

theorem extra (n d a k : Nat) (h : reconciled n d a) (pos : 0 < k) :
    ¬ reconciled n (d+k) a ∧ ¬ reconciled n d (a+k) := by
  unfold reconciled at *
  omega
end TransferBytes

namespace FormalMeter
structure State where
  last : Nat
  ctrl : Nat
  data : Nat

def shut : State := ⟨Lane.closed,Lane.closed,Lane.closed⟩

def step (s : State) (k t e c r l b : Nat) : State × Nat :=
  if e < s.last ∨ s.ctrl > t ∨ s.data > t then (shut,2)
  else
    let d := Lane.reserve k t e c r (if l = 0 then s.ctrl else s.data) l b
    if d = Lane.closed then (shut,2)
    else if d = 0 then (⟨e,s.ctrl,s.data⟩,0)
    else if l = 0 then (⟨e,d,s.data⟩,1) else (⟨e,s.ctrl,d⟩,1)

theorem latched (k t e c r l b : Nat) :
    step shut k t e c r l b = (shut,2) := by
  simp [step,shut,Lane.latched]

theorem regression (s : State) (k t e c r l b : Nat) (h : e < s.last) :
    step s k t e c r l b = (shut,2) := by simp [step,h]

theorem cancel (s : State) (k t e c r l b : Nat) (h : r ≠ 0) :
    step s k t e c r l b = (shut,2) := by
  have x := Authority.fit 1 k t e c r
  unfold Authority.valid at x
  have a : Authority.remaining 1 k t e c r = 0 := by omega
  simp [step,Lane.reserve,a]

theorem commit (s : State) (k t e c r l b : Nat)
    (h : (step s k t e c r l b).2 = 1) :
    s.last ≤ e ∧ (step s k t e c r l b).1.last = e ∧
    (step s k t e c r l b).1.ctrl = (if l = 0 then e+1 else s.ctrl) ∧
    (step s k t e c r l b).1.data = (if l = 0 then s.data else e+1) := by
  by_cases a : e < s.last ∨ s.ctrl > t ∨ s.data > t
  · simp [step,a] at h
  have m : s.last ≤ e := by omega
  let d := Lane.reserve k t e c r (if l = 0 then s.ctrl else s.data) l b
  by_cases p : d = Lane.closed
  · unfold d at p
    simp [step,a,p] at h
  by_cases q : d = 0
  · unfold d at p q
    simp [step,a,q,Lane.closed] at h
  have x := Lane.exact k t e c r (if l = 0 then s.ctrl else s.data) l b ⟨q,p⟩
  unfold d at p q
  have bound : e+1 ≠ Lane.closed := by rw [← x.1]; exact p
  simp only [step, a, ↓reduceIte, x.1, bound, Nat.succ_ne_zero]
  by_cases z : l = 0 <;> simp [z,m]
end FormalMeter

namespace SwapCalibration
def alarmSeconds (mode : Nat) : Nat :=
  if mode = 8 then 720 else if mode ≥ 3 then 360 else 45

def workload (mode : Nat) : Nat := if mode = 8 then 6 else mode

theorem bounded (mode : Nat) : alarmSeconds mode > 0 ∧ alarmSeconds mode + 180 ≤ 7200 := by
  unfold alarmSeconds
  split <;> try split
  all_goals omega

theorem preserved (mode : Nat) (h : mode < 8) :
    workload mode = mode ∧ alarmSeconds mode = (if mode ≥ 3 then 360 else 45) := by
  simp [workload,alarmSeconds,show mode ≠ 8 by omega]

theorem onlySwap (mode : Nat) : alarmSeconds mode > 360 ↔ mode = 8 ∧ workload mode = 6 := by
  unfold alarmSeconds workload
  split <;> try split
  all_goals simp_all <;> omega
end SwapCalibration

namespace CalibrationPath
-- 0 initial, 1 direct, 2 approved relay, 3 permanently rejected.
def observe (previous current : Nat) : Nat :=
  if (current = 1 ∨ current = 2) ∧ (previous = 0 ∨ previous = current)
  then current else 3

theorem reject (sample : Nat) : observe 3 sample = 3 := by
  unfold observe
  split <;> omega

theorem changed (a b : Nat) (nonempty : a ≠ 0) (change : a ≠ b) :
    observe a b = 3 := by simp [observe,nonempty,change]

theorem consistent (xs : List Nat) (start : Nat) (ok : xs.foldl observe start ≠ 3) :
    ∀ x ∈ xs, x = xs.foldl observe start ∧ (x = 1 ∨ x = 2) := by
  induction xs generalizing start with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons] at *
    have sticky : ∀ ys : List Nat, ys.foldl observe 3 = 3 := by
      intro ys
      induction ys with
      | nil => rfl
      | cons y ys h => simpa only [List.foldl_cons,reject] using h
    have v : observe start x ≠ 3 := by
      intro bad
      rw [bad,sticky] at ok
      contradiction
    have hx : x = 1 ∨ x = 2 := by unfold observe at v; split at v <;> omega
    have same : observe start x = x := by unfold observe at *; split <;> simp_all
    have tail := ih _ ok
    intro y hy
    rcases List.mem_cons.mp hy with ident | h
    · subst y
      cases xs with
      | nil => simp [same,hx]
      | cons z zs =>
        have hz := tail z (by simp)
        have eq : x = z := by
          apply Classical.byContradiction
          intro ne
          rw [same,List.foldl_cons,changed x z (by omega) ne,sticky] at ok
          contradiction
        exact ⟨eq.trans hz.1,hx⟩
    · exact tail y h
end CalibrationPath

namespace Withhold
def object (op : Nat) := if op = 514 then 513 else op

def step (phase op bytes matched : Nat) : Nat :=
  if op ≠ 514 ∨ matched ≠ 1 then 0
  else if phase = 1 ∧ bytes = 0 then 2
  else if phase = 2 ∧ bytes = 2097152 then 3 else 0

theorem identity : object 513 = object 514 ∧ object 514 = 513 := by decide

theorem metadata (p o m : Nat) : step p o 0 m ≠ 3 := by
  unfold step
  split <;> simp <;> split <;> decide

theorem commit (p o b m : Nat) : step p o b m = 3 ↔
    p = 2 ∧ o = 514 ∧ b = 2097152 ∧ m = 1 := by
  unfold step
  split <;> try split
  all_goals try split
  all_goals omega

theorem release (o b m : Nat) : step 1 o b m = 2 ↔
    o = 514 ∧ b = 0 ∧ m = 1 := by
  unfold step
  split <;> try split
  all_goals simp_all <;> omega

theorem terminal (p o b m : Nat) (h : p = 0 ∨ p = 3) :
    step p o b m = 0 := by
  rcases h with rfl | rfl <;> simp [step]

theorem once (o b m x y z : Nat) (h : step 2 o b m = 3) :
    step (step 2 o b m) x y z = 0 := by
  rw [h]
  exact terminal _ _ _ _ (Or.inr rfl)
end Withhold

namespace Withhold
def balanced (tx rx ctrl reply : Nat) : Prop :=
  tx = 2103296 ∧ rx = 2103296 ∧ ctrl = 128 ∧ reply = 128

theorem accounting : balanced (2097152 + 128*48) (2097152 + 128*48)
    (64 + 16 + 16 + 16 + 16) (16 + 16 + 64 + 16 + 16) := by
  unfold balanced
  decide

theorem missingBarrier (tx rx ctrl reply : Nat) (h : ctrl = 112 ∨ reply = 112) :
    ¬ balanced tx rx ctrl reply := by
  unfold balanced
  omega
end Withhold

namespace SlotCheck
def action (hashed same : Nat) : Nat :=
  if hashed ≠ 1 then 0 else if same = 0 then 2 else if same = 1 then 1 else 0

theorem commit (h m : Nat) : action h m = 1 ↔ h = 1 ∧ m = 1 := by
  unfold action
  split <;> try split
  all_goals try split
  all_goals omega

theorem fault (h m : Nat) : action h m = 2 ↔ h = 1 ∧ m = 0 := by
  unfold action
  split <;> try split
  all_goals try split
  all_goals omega

theorem noDelivery (h m t : Nat) (bad : action h m = 2) :
    Withhold.step 2 514 2097152 m = 0 ∧ Resident.consume 3 t t 3 m true = 0 := by
  have x := (fault h m).mp bad
  simp [Withhold.step,Resident.consume,Service.step,x.2]

theorem missing (m : Nat) : action 0 m = 0 := by simp [action]
end SlotCheck

namespace PageFault
def range (page : Nat) : Nat := if page < 512 then 4096 * page else 2097152

theorem fits (p : Nat) : range p + 4096 ≤ 2097152 ↔ p < 512 := by
  unfold range
  split <;> omega

theorem disjoint (p q : Nat) (h : p < q) (k : q < 512) :
    range p + 4096 ≤ range q := by
  unfold range
  split <;> omega

theorem replacement : range 0 = 0 ∧ range 511 = 2093056 ∧
    range 511 + 4096 = 2097152 := by decide

theorem isolated (t : Nat) : Withhold.step 2 514 2097152 0 = 0 ∧
    Resident.consume 3 t t 3 0 true = 0 :=
  SlotCheck.noDelivery 1 0 t (by decide)
end PageFault

namespace OldVersion
def version (op : Nat) := if op = 515 ∨ op = 516 then 2 else 1

theorem existing (op : Nat) (h : op ≤ 514) : version op = 1 := by
  unfold version
  split <;> omega

theorem reject (v : Chunk.View) (now : v.key.version = 2) (old : v.received.version = 1) :
    Chunk.propose v = 0 := by
  apply (Chunk.refusal v).mpr
  intro legal
  rw [legal.2.2.1,now] at old
  contradiction

theorem noReceipt (v : Chunk.View) (now : v.key.version = 2)
    (old : v.received.version = 1) (o s l d : Nat) :
    ObjectTrial.result v o s l d = 0 := by
  apply ObjectTrial.stale
  intro h
  rw [h,now] at old
  contradiction

theorem traffic : 128 * (16384+48) = 2103296 ∧ 3248+48 = 3296 ∧
    3248+2103296 = 2106544 := by decide
end OldVersion

namespace OldContent
def reject (op count hashed original current : Nat) : Bool :=
  decide (op = 516 ∧ count = 2097152 ∧ hashed = 1 ∧ original = 1 ∧ current = 0)

theorem exact (o n h a b : Nat) : reject o n h a b = true ↔
    o = 516 ∧ n = 2097152 ∧ h = 1 ∧ a = 1 ∧ b = 0 := by simp [reject]

theorem noCommit (o n h a b t : Nat) (bad : reject o n h a b = true) :
    SlotCheck.action h b = 2 ∧ Resident.consume 3 t t 3 b true = 0 := by
  obtain ⟨_,_,hh,_,hb⟩ := (exact o n h a b).mp bad
  have m := (SlotCheck.fault h b).mpr ⟨hh,hb⟩
  exact ⟨m,(SlotCheck.noDelivery h b t m).2⟩

theorem ambiguous (o n h a : Nat) : reject o n h a a = false := by
  simp [reject]
  omega

theorem restored (v : Nat) (bound : v < 256) :
    255 - (255 - v) = v ∧ 255 - v ≠ v := by omega
end OldContent

namespace Interrupted
def cutoff (short : Nat) : Nat :=
  if short = 0 then 1048576 else if short = 1 then 1048575 else 0

def observed (short payload wire eof : Nat) : Bool :=
  decide (short ≤ 1 ∧ payload = cutoff short ∧ wire = payload + 64*48 ∧ eof = 1)

theorem extent (short payload wire eof : Nat) (ok : observed short payload wire eof = true) :
    63*16384 < payload ∧ payload ≤ 64*16384 ∧ wire ≤ 1051648 ∧ eof = 1 := by
  have h : short ≤ 1 ∧ payload = cutoff short ∧ wire = payload + 64*48 ∧ eof = 1 := of_decide_eq_true ok
  have cases : short = 0 ∨ short = 1 := by omega
  rcases cases with rfl | rfl <;> simp [cutoff] at h <;> omega

theorem noPublication (short payload wire eof ticket : Nat)
    (ok : observed short payload wire eof = true) :
    Withhold.step 2 514 payload 1 = 0 ∧ Resident.consume 3 ticket ticket 3 0 true = 0 := by
  have a := extent _ _ _ _ ok
  have b : payload ≠ 2097152 := by omega
  simp [Withhold.step,b,Resident.consume,Service.step]

theorem incomplete (v : Receipt.View) (h : v.finish < v.total) :
    Receipt.decideRead v ≠ 2 := by
  intro ok
  have e := (Receipt.ready v).mp ok
  omega

theorem shortRead (v : Receipt.View) (h : v.cursor + v.count < v.finish) :
    Receipt.decideRead v = 0 := by
  apply Classical.byContradiction
  intro a
  have b := Receipt.success v a
  unfold Receipt.exactRead at b
  omega

theorem noTimeout (s p w : Nat) : observed s p w 0 = false := by simp [observed]
end Interrupted

namespace Interrupted
def marker (i side : Nat) := 128 + (i+side-1)%127

theorem high (i side : Nat) : 128 ≤ marker i side ∧ marker i side < 255 := by
  unfold marker
  omega

theorem distinct (i : Nat) : marker i 1 ≠ marker i 2 := by
  unfold marker
  omega
end Interrupted

namespace BeforeDecision
def classify (phase decisions eof sent received : Nat) : Nat :=
  if decisions ≠ 0 ∨ eof ≠ 1 ∨ sent ≠ received then 0
  else if phase = 2 ∧ sent = 0 then 1
  else if phase = 4 ∧ sent = 2103296 then 2 else 0

theorem before (p d e a b : Nat) : classify p d e a b = 1 ↔
    p = 2 ∧ d = 0 ∧ e = 1 ∧ a = 0 ∧ b = 0 := by
  unfold classify
  split <;> try split
  all_goals try split
  all_goals omega

theorem prepared (p d e a b : Nat) : classify p d e a b = 2 ↔
    p = 4 ∧ d = 0 ∧ e = 1 ∧ a = 2103296 ∧ b = 2103296 := by
  unfold classify
  split <;> try split
  all_goals try split
  all_goals omega

theorem frozen (p d e a b : Nat) (h : d ≠ 0) :
    classify p d e a b = 0 := by simp [classify,h]

theorem terminate (p t : Nat) : Resident.consume p t t p 0 true = 0 := by
  simp [Resident.consume,Service.step]

theorem control : 3248 + 64 + 16 + 16 + 16 = 3360 ∧ 3248 + 16 + 16 = 3280 := by decide
end BeforeDecision

namespace LostReply
def trace (phase : Nat) : List Nat → List Nat
  | [] => [phase]
  | event :: rest => phase :: trace (Decision.step 6 1 6 1 phase event) rest

theorem promise : trace 1 [1,4,2,3] = [1,2,2,3,4] := by decide
theorem settle : trace 1 [1,2,3,3] = [1,2,3,4,4] := by decide

theorem lookup (g i : Nat) (hg : 0 < g) (hi : 0 < i) :
    Decision.step g i g i (Decision.step g i g i 1 1) 4 = 2 := by
  simp [Decision.step,Decision.valid,hg,hi]

theorem noSecondRelease (g i : Nat) :
    Decision.step g i g i (Decision.step g i g i 3 3) 3 = Decision.step g i g i 3 3 :=
  Decision.replay _ _ _ _ _ _

theorem accounting : 3248+64+16+16+5*16 = 3424 ∧ 3248+64+16+16+4*16 = 3408 := by decide
end LostReply

namespace DecisionEOF
def retained (a b eof : Nat) : Nat :=
  if eof = 1 ∧ a = 1 ∧ b = 2 then 1
  else if eof = 1 ∧ a = 3 ∧ b = 3 then 2 else 0

theorem boundary (a b e : Nat) : retained a b e ≠ 0 ↔
    e = 1 ∧ ((a = 1 ∧ b = 2) ∨ (a = 3 ∧ b = 3)) := by
  unfold retained
  split <;> try split
  all_goals omega

theorem noRelease (a b e : Nat) (h : retained a b e ≠ 0) : a < 4 ∧ b < 4 := by
  rw [boundary] at h
  omega

theorem promised (g : Nat) (h : 0 < g) :
    retained 1 (Decision.step g 1 g 1 1 1) 1 = 1 := by
  simp [retained,Decision.step,Decision.valid,h]

theorem published (g : Nat) (h : 0 < g) :
    retained (Decision.step g 1 g 1 2 2) (Decision.step g 1 g 1 2 2) 1 = 2 := by
  simp [retained,Decision.step,Decision.valid,h]

theorem closed (a b : Nat) : retained a b 0 = 0 := by simp [retained]
end DecisionEOF

namespace FullSequence
def ticket (i e : Nat) :=
  if 1 ≤ i ∧ i ≤ 1152 ∧ 2 ≤ e ∧ e ≤ 5 then 4*(i-1)+e else 0

theorem bounded (i e : Nat) (h : ticket i e ≠ 0) :
    2 ≤ ticket i e ∧ ticket i e ≤ 4609 ∧ 1 ≤ i ∧ i ≤ 1152 ∧ 2 ≤ e ∧ e ≤ 5 := by
  unfold ticket at *
  split at h
  · rename_i a
    rw [ite_eq_left a]
    omega
  · contradiction

theorem injective (i e j f : Nat) (h : ticket i e ≠ 0) (k : ticket i e = ticket j f) :
    i = j ∧ e = f := by
  have a := bounded _ _ h
  have b := bounded j f (by omega)
  unfold ticket at k
  split at k <;> split at k <;> omega

theorem consecutive (i : Nat) (h : 1 ≤ i) (k : i < 1152) :
    ticket i 5 + 1 = ticket (i+1) 2 := by
  unfold ticket
  split <;> split <;> omega

theorem cycle (i : Nat) (a : 1 ≤ i) (b : i ≤ 1152) :
    [2,3,4,5].map (fun e => Resident.consume e (ticket i e) (ticket i e) e 1 true) =
    [3,4,5,2] := by
  have pos (e : Nat) (x : 2 ≤ e) (y : e ≤ 5) : ticket i e ≠ 0 := by
    unfold ticket
    split <;> omega
  simp [Resident.consume,Service.step,pos 2 (by decide) (by decide),
    pos 3 (by decide) (by decide),pos 4 (by decide) (by decide),pos 5 (by decide) (by decide)]

theorem replay (i j : Nat) (h : i ≠ j) :
    Resident.consume 2 (ticket i 2) (ticket j 2) 2 1 true = 0 := by
  apply Classical.byContradiction
  intro bad
  have a := Resident.authorized _ _ _ _ _ _ bad
  exact h (injective _ _ _ _ a.2.1 a.2.2.1.symm).1
end FullSequence

namespace PoolFrame
def wire (op sender : Nat) :=
  if 1 ≤ op ∧ op ≤ 384 ∧ sender = 1 then op
  else if 385 ≤ op ∧ op ≤ 1152 ∧ 1 ≤ sender ∧ sender ≤ 2
    then 384 + 2*(op-385) + sender else 0

theorem bound (o s : Nat) : wire o s ≤ 1920 := by
  unfold wire
  split <;> try split
  all_goals omega

theorem unique (o s p t : Nat) (h : wire o s ≠ 0) (k : wire o s = wire p t) :
    o = p ∧ s = t := by
  unfold wire at *
  split at h <;> repeat' split at k
  all_goals repeat' split at h
  all_goals omega

theorem fill (o : Nat) (a : 1 ≤ o) (b : o ≤ 384) :
    wire o 1 = o ∧ wire o 2 = 0 := by
  simp [wire,a,b]
  omega

theorem pair (o : Nat) (a : 385 ≤ o) (b : o ≤ 1152) :
    384 < wire o 1 ∧ wire o 1 + 1 = wire o 2 := by
  unfold wire
  repeat' split
  all_goals omega

theorem bytes : 1920*128*48 = 11796480 ∧ 1920*2097152 = 4026531840 := by decide
end PoolFrame

namespace PoolFrame
def block (o s : Nat) :=
  if o ≤ 384 then 383+o
  else if o ≤ 768 then
    if s = 1 then o-385 else 384+(5*(o-385)+1)%384
  else if s = 1 then 767-(o-769) else (7*(o-769)+3)%384

def version (o s : Nat) := if o ≤ 384 ∨ (o ≤ 768 ∧ s = 2) then 1 else 2
def slot (o : Nat) := if o ≤ 384 then o else 385

theorem layout (o s : Nat) (h : wire o s ≠ 0) :
    block o s < 768 ∧ 1 ≤ slot o ∧ slot o ≤ 385 ∧
    (version o s = 1 ∨ version o s = 2) := by
  have valid : 1 ≤ o ∧ o ≤ 1152 := by
    unfold wire at h
    split at h <;> try split at h
    all_goals omega
  unfold block version slot
  repeat' split
  all_goals omega

theorem sides (o : Nat) (a : 385 ≤ o) (b : o ≤ 1152) :
    block o 1 ≠ block o 2 ∧ version o 1 = 2 := by
  unfold block version
  repeat' split
  all_goals omega

theorem fillSlot (o : Nat) (a : 1 ≤ o) (b : o ≤ 384) :
    block o 1 = 384 + (slot o - 1) ∧ version o 1 = 1 := by
  simp [block,slot,version,b]
  omega
end PoolFrame

namespace SparseCycle
def operations := [17,384,388,615,769]
def step (cursor op ready : Nat) :=
  if 1 ≤ cursor ∧ cursor ≤ 5 ∧ operations[cursor-1]? = some op ∧ ready = 1
  then cursor+1 else 0

theorem route : operations.map (fun o => PoolFrame.block o 1) = [400,767,3,230,767] ∧
    [388,615,769].map (fun o => PoolFrame.block o 2) = [400,767,3] := by decide

theorem versions : operations.map (fun o => PoolFrame.version o 1) = [1,1,2,2,2] ∧
    [388,615,769].map (fun o => PoolFrame.version o 2) = [1,1,2] := by decide

theorem progress : operations.foldl (fun c o => step c o 1) 1 = 6 := by decide

theorem stale (c o r : Nat) (h : operations[c-1]? ≠ some o) :
    step c o r = 0 := by simp [step,h]

theorem failed (c o p : Nat) : step (step c o 0) p 1 = 0 := by simp [step]

theorem accounting : 3248+5*2103296 = 10519728 ∧ 3248+3*2103296 = 6313136 := by decide
end SparseCycle

namespace LockedCycle
def slot (role index : Nat) : Nat :=
  if (role = 1 ∨ role = 2) ∧ index < 3 then
    if index = 2 then 384 else if role = 1 then (if index = 0 then 3 else 230)
    else if index = 0 then 16 else 383
  else 392

theorem range (r i : Nat) :
    slot r i < 392 ↔ (r = 1 ∨ r = 2) ∧ i < 3 := by
  unfold slot
  repeat' split
  all_goals omega

theorem distinct (r i j : Nat) (a : slot r i < 392) (b : slot r i = slot r j) : i = j := by
  have x := (range r i).mp a
  have y := (range r j).mp (by omega)
  unfold slot at b
  rw [ite_eq_left x,ite_eq_left y] at b
  repeat' split at b
  all_goals omega

theorem fit (r i p : Nat) (h : slot r i < 392) (k : p < 2097152) :
    slot r i * 2097152 + p < 822083584 := by omega

theorem snapshots (a b : Mapping.Sample) (h : Mapping.verdict a = 2)
    (k : Mapping.verdict b = 2) :
    Mapping.valid a 1 822083584 ∧ Mapping.valid b 1 822083584 :=
  ⟨(Mapping.exactPool a).mp h,(Mapping.exactPool b).mp k⟩
end LockedCycle

namespace MatchedRoute
def fill (i : Nat) := if i < 384 then 1 + ((5*i+1)%384) else 0
def swap (i : Nat) := if i < 384 then 385+i else 0

theorem bounds (i : Nat) (h : i < 384) :
    1 ≤ fill i ∧ fill i ≤ 384 ∧ 385 ≤ swap i ∧ swap i ≤ 768 := by
  simp [fill,swap,h]
  omega

theorem same (i : Nat) (h : i < 384) :
    PoolFrame.block (fill i) 1 = PoolFrame.block (swap i) 2 ∧
    PoolFrame.block (swap i) 1 = i := by
  have a := bounds i h
  unfold PoolFrame.block
  rw [ite_eq_left a.2.1,ite_eq_right (by omega : ¬swap i ≤ 384),ite_eq_left a.2.2.2]
  simp [fill,swap,h,show ¬385+i ≤ 384 by omega,show 385+i ≤ 768 by omega]
  all_goals omega

theorem unique (i j : Nat) (a : i < 384) (b : j < 384) (h : fill i = fill j) :
    i = j := by
  simp [fill,a,b] at h
  omega

theorem groups (i : Nat) (h : i < 96) : i / 32 < 3 ∧ (i / 32)*32 + i%32 = i := by omega
theorem reject (i : Nat) (h : 384 ≤ i) : fill i = 0 ∧ swap i = 0 := by
  simp [fill,swap,Nat.not_lt.mpr h]
end MatchedRoute

namespace LockedCalibration
def step (n c op verified : Nat) :=
  if (n = 8 ∨ n = 96) ∧ 1 ≤ c ∧ c ≤ 2*n ∧ verified = 1 ∧
      op = (if c ≤ n then MatchedRoute.fill (c-1) else MatchedRoute.swap (c-1-n))
  then c+1 else 0

theorem advance (n c o v : Nat) (h : step n c o v ≠ 0) :
    (n = 8 ∨ n = 96) ∧ 1 ≤ c ∧ c ≤ 2*n ∧ v = 1 ∧ step n c o v = c+1 := by
  unfold step at *
  repeat' split at h
  all_goals repeat' split
  all_goals omega

theorem terminal (n c o v : Nat) (h : n = 8 ∨ n = 96) :
    step n c o v = 2*n+1 ↔ c = 2*n ∧ o = 384+n ∧ v = 1 := by
  unfold step MatchedRoute.swap
  repeat' split
  all_goals omega

theorem stop (n o v : Nat) : step n 0 o v = 0 := by simp [step]

theorem ticket (n c o v : Nat) (h : step n c o v ≠ 0) :
    FullSequence.ticket c 5 = 4*c+1 := by
  have a := advance n c o v h
  unfold FullSequence.ticket
  split <;> omega

theorem scratch (i : Nat) (h : i < 96) :
    i*2097152 + 2097152 ≤ 805306368 ∧
    (MatchedRoute.fill i - 1)*2097152 + 2097152 ≤ 805306368 := by
  have a := MatchedRoute.bounds i (by omega)
  omega

theorem traffic : 96*2*2103296 = 403832832 ∧ 96*2103296 = 201916416 := by decide
end LockedCalibration

namespace LockedCalibration
def alarmSeconds (mode : Nat) := if mode = 27 then 1800 else SwapCalibration.alarmSeconds mode

theorem capped (m : Nat) : 0 < alarmSeconds m ∧ alarmSeconds m + 300 ≤ 7200 := by
  unfold alarmSeconds SwapCalibration.alarmSeconds
  repeat' split
  all_goals omega

theorem unchanged (m : Nat) (h : m ≠ 27) :
    alarmSeconds m = SwapCalibration.alarmSeconds m := by simp [alarmSeconds,h]

theorem control (n : Nat) :
    3248 + 4*16 + n*2*128 + 2*n*2*16 = 3312 + 320*n ∧
    3248 + 4*16 + 2*n*2*16 = 3312 + 64*n := by omega
end LockedCalibration

namespace LockedCalibration
def budget (remaining : Nat) := min remaining 75000
theorem deadline (left : Nat) : budget left ≤ left ∧ budget left ≤ 75000 ∧
    (budget left = 0 ↔ left = 0) := by unfold budget; omega
end LockedCalibration

namespace SpacedData
def step (s : Pace.State) (e : Pace.Event) : Nat × Pace.State :=
  let p := Pace.step s e
  if p.1 = 1 ∧ e.lane = 1 then
    (1,⟨p.2.ctrl,min Pace.deadline (e.tick+4)⟩)
  else p

theorem samePermit (s : Pace.State) (e : Pace.Event) :
    (step s e).1 = (Pace.step s e).1 := by
  unfold step
  dsimp
  split <;> simp_all

theorem control (s : Pace.State) (e : Pace.Event) (h : e.lane = 0) :
    step s e = Pace.step s e := by simp [step,h]

theorem advance (s : Pace.State) (e : Pace.Event) (ok : (step s e).1 = 1) (h : e.lane = 1) :
    (step s e).2.data = min Pace.deadline (e.tick+4) ∧ (step s e).2.ctrl = s.ctrl := by
  rw [samePermit] at ok
  have a := Pace.admitted s e ok
  rcases a.2.2.2 with a | a
  · omega
  · simp [step,ok,h,a.2.2.2]

theorem gap (s : Pace.State) (e f : Pace.Event) (h : e.lane = 1) (k : f.lane = 1)
    (a : (step s e).1 = 1) (b : (step (step s e).2 f).1 = 1) :
    e.tick + 4 ≤ f.tick := by
  have eq := (advance s e a h).1
  rw [samePermit] at b
  have p := Pace.admitted _ _ b
  rcases p.2.2.2 with q | q <;> omega

def burst (spaced lane pending : Nat) :=
  if spaced ≠ 0 ∧ lane = 1 then min pending 4096 else pending

theorem burstBound (s l n : Nat) : burst s l n ≤ n ∧
    (s ≠ 0 → l = 1 → burst s l n ≤ 4096) ∧ (l = 0 → burst s l n = n) := by
  unfold burst
  split <;> omega

theorem burstProgress (s l n got : Nat) (h : 0 < got) (k : got ≤ burst s l n) :
    n - got < n ∧ got + (n - got) = n := by
  have v := (burstBound s l n).1
  omega

theorem frameExact : 4 * burst 1 1 16384 = 16384 ∧ burst 1 1 48 = 48 := by decide
end SpacedData

namespace BinaryManifest
def offset (block version : Nat) :=
  if block < 768 ∧ (version = 1 ∨ version = 2)
  then block*64 + (version-1)*32 else 49152

theorem extent (b v : Nat) :
    offset b v + 32 ≤ 49152 ↔ b < 768 ∧ (v = 1 ∨ v = 2) := by
  unfold offset
  split <;> omega

theorem unique (b v i k : Nat) (h : offset b v < 49152) (q : offset b v = offset i k) :
    b = i ∧ v = k := by
  unfold offset at *
  split at h <;> repeat' split at q
  all_goals omega

theorem identity (b v i k : Nat) (h : offset b v < 49152)
    (bad : b ≠ i ∨ v ≠ k) : offset b v ≠ offset i k := by
  intro eq
  have a := unique b v i k h eq
  omega

theorem table : 768*2*32 = 49152 ∧ offset 767 2 + 32 = 49152 := by decide
theorem control (n : Nat) :
    3248 + 4*16 + n*2*(32+64) + 2*n*2*16 = 3312 + 256*n ∧
    3248 + 4*(32+64) + 5*2*16 + 16 = 3808 := by omega
end BinaryManifest

namespace FullRoute
def slot (role phase i : Nat) :=
  if 1 ≤ role ∧ role ≤ 2 ∧ phase ≤ 2 ∧ i < 384 then
    if phase = 0 then i
    else if phase = 1 then
      if role = 1 then i else (5*i+1)%384
    else if role = 1 then (77*(766-i))%384 else (5*((7*i+3)%384)+1)%384
  else 384

theorem bounds (r p i : Nat) :
    slot r p i < 384 ↔ 1 ≤ r ∧ r ≤ 2 ∧ p ≤ 2 ∧ i < 384 := by
  unfold slot
  repeat' split
  all_goals omega

theorem first (i : Nat) (h : i < 384) :
    slot 1 1 i = Visit.block 384 1 0 i ∧
    384 + slot 2 1 i = Visit.block 384 1 1 i := by
  simp [slot,Visit.block,Visit.supported,h]

theorem second (i : Nat) (h : i < 384) :
    PoolFrame.block (385 + slot 1 2 i) 2 = Visit.block 384 2 0 i ∧
    slot 2 2 i = slot 2 1 (Visit.block 384 2 1 i) := by
  have a : slot 1 2 i < 384 := (bounds _ _ _).mpr (by omega)
  simp only [PoolFrame.block, ite_eq_right (show ¬385 + slot 1 2 i ≤ 384 by omega),
    ite_eq_left (show 385 + slot 1 2 i ≤ 768 by omega)]
  simp [slot,Visit.block,Visit.supported,h]
  all_goals omega

theorem distinct (r p i j : Nat) (a : slot r p i < 384) (e : slot r p i = slot r p j) :
    i = j := by
  have x := (bounds _ _ _).mp a
  have y := (bounds r p j).mp (by omega)
  simp only [slot,ite_eq_left x,ite_eq_left y] at e
  repeat' split at e
  all_goals omega

theorem reads (a : Nat) (es : List Progress.Record)
    (h : es.foldl (Progress.step 384 a) 1 = 1537) : es.length = 1536 := by
  have t := Progress.prefixCount 384 a es (by omega)
  omega
end FullRoute

namespace FullTrial
def work (f x l setup : Nat) :=
  Authority.remaining 1 1 (Window.deadline 384 f x l (21600000 - setup)) 0 30000 0

theorem admitWork (f x l setup : Nat) :
    work f x l setup > 0 ↔
    f > 0 ∧ x > 0 ∧ l > 0 ∧ 30000 < 36*f + 72*x + 3*l ∧
    setup + 36*f + 72*x + 3*l ≤ 21600000 := by
  unfold work
  rw [Authority.fit]
  simp [Window.deadline, Window.allowed, Window.required, Authority.valid]
  split <;> omega

theorem wall (f x l setup : Nat) (h : work f x l setup > 0) :
    setup + work f x l setup + 30000 ≤ 21600000 := by
  have a := Window.within 384 f x l (21600000 - setup)
  have b := (admitWork _ _ _ _).mp h
  have c := Authority.reserve 1 1 (Window.deadline 384 f x l (21600000 - setup)) 0 30000 0 h
  unfold work at *
  omega

def stall (sample : Nat) := if 0 < sample ∧ sample ≤ 75000 then max 30000 (4*sample) else 0
theorem stallBound (s : Nat) :
    stall s ≤ 300000 ∧ (stall s ≠ 0 ↔ 0 < s ∧ s ≤ 75000) := by
  unfold stall
  split <;> omega

theorem accounting :
    3248 + 16*2 + 16*6 + 768*96 + 1152*32 = 113968 ∧
    3248 + 16*2 + 16*6 + 1152*32 = 40240 ∧
    3248 + 1152*2103296 = 2423000240 ∧
    3248 + 768*2103296 = 1615334576 := by decide
end FullTrial

namespace FullTrial
def failure (op stage : Nat) :=
  if 1 ≤ op ∧ op ≤ 1152 ∧ 1 ≤ stage ∧ stage ≤ 8 then 8*(op-1)+stage else 0

theorem faultRange (o s : Nat) :
    (failure o s ≠ 0 ↔ 1 ≤ o ∧ o ≤ 1152 ∧ 1 ≤ s ∧ s ≤ 8) ∧ failure o s ≤ 9216 := by
  unfold failure
  split <;> omega

theorem faultUnique (o s p t : Nat) (h : failure o s ≠ 0) (e : failure o s = failure p t) :
    o = p ∧ s = t := by
  have a := (faultRange o s).1.mp h
  have b := (faultRange p t).1.mp (by omega)
  simp only [failure,ite_eq_left a,ite_eq_left b] at e
  omega

theorem progressGroup (o : Nat) (h : 1 ≤ o ∧ o ≤ 1152) (k : o%32 = 0) :
    1 ≤ o/32 ∧ o/32 ≤ 36 ∧ 32*(o/32) = o := by omega
end FullTrial

namespace TransferAudit
def amount (n role op : Nat) := if role = 1 ∨ n < op then 2103296 else 0

def step (n role cursor op sent received : Nat) :=
  if (n = 384 ∨ n = 1536) ∧ (role = 1 ∨ role = 2) ∧
     cursor = op ∧ 1 ≤ op ∧ op ≤ 3*n ∧
     sent = amount n role op ∧
     received = amount n (3-role) op
  then op+1 else 0

theorem advance (n r c o s t : Nat) (h : step n r c o s t ≠ 0) :
    c = o ∧ o > 0 ∧ o ≤ 3*n ∧ step n r c o s t = c+1 ∧ c ≤ 4608 := by
  unfold step at *
  split at h
  · rename_i valid
    rw [ite_eq_left valid]
    omega
  · contradiction

theorem mirror (n c o s t : Nat) : step n 1 c o s t = step n 2 c o t s := by
  simp [step,and_comm]

theorem replay (n r c o s t : Nat) :
    step n r (step n r c o s t) o s t = 0 := by
  by_cases h : step n r c o s t = 0
  · rw [h]
    unfold step
    split <;> omega
  · have a := advance n r c o s t h
    rw [a.2.2.2.1]
    unfold step
    split <;> omega

theorem charge (n r c o s t : Nat) (h : step n r c o s t ≠ 0) :
    s + t = (if o ≤ n then 2097152 + 128*48 else 2*(2097152 + 128*48)) := by
  unfold step at h
  split at h
  · rename_i ok
    rcases ok with ⟨_, hrole, _, _, _, hs, ht⟩
    rw [hs,ht]
    unfold amount
    repeat' split
    all_goals omega
  · contradiction
end TransferAudit

namespace Dependency

def pick (phase draw : Nat) :=
  if phase < 2 then 385 + 384*phase + draw%384 else 0

theorem target (p d : Nat) (hp : p < 2) :
    let op := pick p d
    385 ≤ op ∧ op ≤ 1152 ∧ PoolFrame.version op 2 = p+1 ∧
    (if p = 0 then 384 ≤ PoolFrame.block op 2 ∧ PoolFrame.block op 2 < 768
     else PoolFrame.block op 2 < 384) := by
  dsimp only [pick,PoolFrame.version,PoolFrame.block]
  repeat' split
  all_goals omega

def next (state op reply bytes verified : Nat) :=
  if 385 ≤ op ∧ op ≤ 1152 ∧ op = reply ∧ verified = 1 then
    if state = 1 ∧ bytes = 0 then 2
    else if state = 2 ∧ bytes = 2103296 then 3 else 0
  else 0

theorem release (s o r n v : Nat) :
    next s o r n v = 3 ↔ 385 ≤ o ∧ o ≤ 1152 ∧ o = r ∧
    v = 1 ∧ s = 2 ∧ n = 2097152 + 128*48 := by
  unfold next
  repeat' split
  all_goals omega

theorem noPayload (o r v : Nat) : next 1 o r 0 v ≠ 3 ∧ next 3 o r 2103296 v = 0 := by
  unfold next
  repeat' split
  all_goals omega

def work (f x l setup : Nat) :=
  let total := 36*f + 36*x + 3*l + 180000
  if 0 < f ∧ 0 < x ∧ 0 < l ∧ setup + total ≤ 7200000 then total - 30000 else 0

theorem ceiling (f x l setup : Nat) (h : work f x l setup ≠ 0) :
    setup + work f x l setup + 30000 ≤ 7200000 ∧
    work f x l setup + 30000 = 3*(12*f+12*x+l+60000) := by
  unfold work at *
  dsimp only at *
  split at h
  · rename_i ok
    rw [ite_eq_left ok]
    omega
  · contradiction

theorem totals :
    3248+32+64+768*96+768*32+2*48 = 101744 ∧
    3248+32+64+768*32+2*64 = 28048 ∧
    3248+768*2103296 = 1615334576 ∧ 3248+386*2103296 = 811875504 := by decide
end Dependency

namespace LargeFrame
def wire (op sender : Nat) :=
  if 1 ≤ op ∧ op ≤ 1536 ∧ sender = 1 then op
  else if 1537 ≤ op ∧ op ≤ 4608 ∧ 1 ≤ sender ∧ sender ≤ 2
    then 1536 + 2*(op-1537) + sender else 0

theorem bound (o s : Nat) : wire o s ≤ 7680 := by
  unfold wire
  split <;> try split
  all_goals omega

theorem unique (o s p t : Nat) (h : wire o s ≠ 0) (k : wire o s = wire p t) :
    o = p ∧ s = t := by
  unfold wire at *
  split at h <;> repeat' split at k
  all_goals repeat' split at h
  all_goals omega

theorem fill (o : Nat) (a : 1 ≤ o) (b : o ≤ 1536) :
    wire o 1 = o ∧ wire o 2 = 0 := by
  simp [wire,a,b]
  omega

theorem pair (o : Nat) (a : 1537 ≤ o) (b : o ≤ 4608) :
    1536 < wire o 1 ∧ wire o 1 + 1 = wire o 2 := by
  unfold wire
  repeat' split
  all_goals omega

theorem bytes : 7680*128*48 = 47185920 ∧ 7680*2097152 = 16106127360 := by decide
end LargeFrame

namespace LargeFrame
def block (o s : Nat) :=
  if o ≤ 1536 then 1535+o
  else if o ≤ 3072 then
    if s = 1 then o-1537 else 1536+(5*(o-1537)+1)%1536
  else if s = 1 then 3071-(o-3073) else (7*(o-3073)+3)%1536

def version (o s : Nat) := if o ≤ 1536 ∨ (o ≤ 3072 ∧ s = 2) then 1 else 2
def slot (o : Nat) := if o ≤ 1536 then o else 1537

theorem layout (o s : Nat) (h : wire o s ≠ 0) :
    block o s < 3072 ∧ 1 ≤ slot o ∧ slot o ≤ 1537 ∧
    (version o s = 1 ∨ version o s = 2) := by
  have valid : 1 ≤ o ∧ o ≤ 4608 := by
    unfold wire at h
    split at h <;> try split at h
    all_goals omega
  unfold block version slot
  repeat' split
  all_goals omega

theorem sides (o : Nat) (a : 1537 ≤ o) (b : o ≤ 4608) :
    block o 1 ≠ block o 2 ∧ version o 1 = 2 := by
  unfold block version
  repeat' split
  all_goals omega

theorem fillSlot (o : Nat) (a : 1 ≤ o) (b : o ≤ 1536) :
    block o 1 = 1536 + (slot o - 1) ∧ version o 1 = 1 := by
  simp [block,slot,version,b]
  omega
end LargeFrame

namespace LargeMatched
def fill (i : Nat) := if i < 1536 then 1 + ((5*i+1)%1536) else 0
def swap (i : Nat) := if i < 1536 then 1537+i else 0

theorem bounds (i : Nat) (h : i < 1536) :
    1 ≤ fill i ∧ fill i ≤ 1536 ∧ 1537 ≤ swap i ∧ swap i ≤ 3072 := by
  simp [fill,swap,h]
  omega

theorem same (i : Nat) (h : i < 1536) :
    LargeFrame.block (fill i) 1 = LargeFrame.block (swap i) 2 ∧
    LargeFrame.block (swap i) 1 = i := by
  have a := bounds i h
  unfold LargeFrame.block
  rw [ite_eq_left a.2.1,ite_eq_right (by omega : ¬swap i ≤ 1536),ite_eq_left a.2.2.2]
  simp [fill,swap,h,show ¬1537+i ≤ 1536 by omega,show 1537+i ≤ 3072 by omega]
  all_goals omega

theorem unique (i j : Nat) (a : i < 1536) (b : j < 1536) (h : fill i = fill j) :
    i = j := by
  simp [fill,a,b] at h
  omega

theorem groups (i : Nat) (h : i < 96) : i / 32 < 3 ∧ (i / 32)*32 + i%32 = i := by omega
theorem reject (i : Nat) (h : 1536 ≤ i) : fill i = 0 ∧ swap i = 0 := by
  simp [fill,swap,Nat.not_lt.mpr h]
end LargeMatched

namespace LargeManifest
def offset (block version : Nat) :=
  if block < 3072 ∧ (version = 1 ∨ version = 2)
  then block*64 + (version-1)*32 else 196608

theorem extent (b v : Nat) :
    offset b v + 32 ≤ 196608 ↔ b < 3072 ∧ (v = 1 ∨ v = 2) := by
  unfold offset
  split <;> omega

theorem unique (b v i k : Nat) (h : offset b v < 196608) (q : offset b v = offset i k) :
    b = i ∧ v = k := by
  unfold offset at *
  split at h <;> repeat' split at q
  all_goals omega

theorem identity (b v i k : Nat) (h : offset b v < 196608)
    (bad : b ≠ i ∨ v ≠ k) : offset b v ≠ offset i k := by
  intro eq
  have a := unique b v i k h eq
  omega

theorem table : 3072*2*32 = 196608 ∧ offset 3071 2 + 32 = 196608 := by decide
theorem control (n : Nat) :
    3248 + 4*16 + n*2*(32+64) + 2*n*2*16 = 3312 + 256*n ∧
    3248 + 4*(32+64) + 5*2*16 + 16 = 3808 := by omega
end LargeManifest

namespace LargeCalibration
def step (n c op verified : Nat) :=
  if (n = 8 ∨ n = 96) ∧ 1 ≤ c ∧ c ≤ 2*n ∧ verified = 1 ∧
      op = (if c ≤ n then LargeMatched.fill (c-1) else LargeMatched.swap (c-1-n))
  then c+1 else 0

theorem advance (n c o v : Nat) (h : step n c o v ≠ 0) :
    (n = 8 ∨ n = 96) ∧ 1 ≤ c ∧ c ≤ 2*n ∧ v = 1 ∧ step n c o v = c+1 := by
  unfold step at *
  repeat' split at h
  all_goals repeat' split
  all_goals omega

theorem terminal (n c o v : Nat) (h : n = 8 ∨ n = 96) :
    step n c o v = 2*n+1 ↔ c = 2*n ∧ o = 1536+n ∧ v = 1 := by
  unfold step LargeMatched.swap
  repeat' split
  all_goals omega

theorem stop (n o v : Nat) : step n 0 o v = 0 := by simp [step]

theorem ticket (n c o v : Nat) (h : step n c o v ≠ 0) :
    FullSequence.ticket c 5 = 4*c+1 := by
  have a := advance n c o v h
  unfold FullSequence.ticket
  split <;> omega

theorem scratch (i : Nat) (h : i < 96) :
    i*2097152 + 2097152 ≤ 3221225472 ∧
    (LargeMatched.fill i - 1)*2097152 + 2097152 ≤ 3221225472 := by
  have a := LargeMatched.bounds i (by omega)
  omega

theorem traffic : 96*2*2103296 = 403832832 ∧ 96*2103296 = 201916416 := by decide
end LargeCalibration

namespace LargeCalibration
def alarmSeconds (m : Nat) := if m = 30 then 1800 else LockedCalibration.alarmSeconds m

theorem alarm (m : Nat) : 0 < alarmSeconds m ∧ alarmSeconds m + 300 ≤ 7200 := by
  have a := LockedCalibration.capped m
  unfold alarmSeconds
  split <;> omega

theorem placement (i : Nat) (h : i < 96) :
    LargeMatched.fill i - 1 = (5*i+1)%1536 ∧
    LargeFrame.block (LargeMatched.fill i) 1 < 3072 := by
  have a := LargeMatched.bounds i (by omega)
  constructor
  · simp [LargeMatched.fill,show i < 1536 by omega]
  · unfold LargeFrame.block
    rw [ite_eq_left a.2.1]
    omega

theorem mapping (i : Nat) (h : i < 4) :
    i*822083584 + 200704*4096 ≤ 3288334336 ∧
    3221225472 + 32*2097152 = 3288334336 := by omega

theorem controls (n : Nat) :
    3248 + 3*16 + n*2*96 + 2*n*2*16 = 3296 + 256*n ∧
    3248 + 3*16 + 2*n*2*16 = 3296 + 64*n := by omega
end LargeCalibration

namespace NativeCalibration
def profile (m : Nat) := if m = 31 ∨ m = 32 then m-2 else m
def spaced (m : Nat) := if m = 31 ∨ m = 32 then 0 else 1

theorem select (m : Nat) : spaced m = 0 ↔ m = 31 ∨ m = 32 := by
  unfold spaced
  split <;> omega

theorem shape (m : Nat) (h : spaced m = 0) :
    (m = 31 ∧ profile m = 29) ∨ (m = 32 ∧ profile m = 30) := by
  rw [select] at h
  unfold profile
  split <;> omega

theorem legacy (m : Nat) (h : m ≤ 30) : profile m = m ∧ spaced m = 1 := by
  unfold profile spaced
  split <;> omega

theorem window (m : Nat) :
    LargeCalibration.alarmSeconds (profile m) + 300 ≤ 7200 :=
  (LargeCalibration.alarm (profile m)).2

theorem write (m lane n : Nat) (h : spaced m = 0) :
    SpacedData.burst (spaced m) lane n = n := by simp [SpacedData.burst,h]

theorem limit (s : Pace.State) (es : List Pace.Event) (start : Nat)
    (h : ∀ e ∈ es, start ≤ e.tick ∧ e.tick < start+1001) :
    Pace.total s es + 3546112 ≤ 20971520 := by
  have a := Pace.rolling s es start h
  omega
end NativeCalibration

namespace LargeSequence
def ticket (i e : Nat) :=
  if 1 ≤ i ∧ i ≤ 4608 ∧ 2 ≤ e ∧ e ≤ 5 then 4*(i-1)+e else 0

theorem bounded (i e : Nat) (h : ticket i e ≠ 0) :
    2 ≤ ticket i e ∧ ticket i e ≤ 18433 ∧ 1 ≤ i ∧ i ≤ 4608 ∧ 2 ≤ e ∧ e ≤ 5 := by
  unfold ticket at *
  split at h
  · rename_i a
    rw [ite_eq_left a]
    omega
  · contradiction

theorem injective (i e j f : Nat) (h : ticket i e ≠ 0) (k : ticket i e = ticket j f) :
    i = j ∧ e = f := by
  have a := bounded _ _ h
  have b := bounded j f (by omega)
  unfold ticket at k
  split at k <;> split at k <;> omega

theorem consecutive (i : Nat) (h : 1 ≤ i) (k : i < 4608) :
    ticket i 5 + 1 = ticket (i+1) 2 := by
  unfold ticket
  split <;> split <;> omega

theorem cycle (i : Nat) (a : 1 ≤ i) (b : i ≤ 4608) :
    [2,3,4,5].map (fun e => Resident.consume e (ticket i e) (ticket i e) e 1 true) =
    [3,4,5,2] := by
  have pos (e : Nat) (x : 2 ≤ e) (y : e ≤ 5) : ticket i e ≠ 0 := by
    unfold ticket
    split <;> omega
  simp [Resident.consume,Service.step,pos 2 (by decide) (by decide),
    pos 3 (by decide) (by decide),pos 4 (by decide) (by decide),pos 5 (by decide) (by decide)]

theorem replay (i j : Nat) (h : i ≠ j) :
    Resident.consume 2 (ticket i 2) (ticket j 2) 2 1 true = 0 := by
  apply Classical.byContradiction
  intro bad
  have a := Resident.authorized _ _ _ _ _ _ bad
  exact h (injective _ _ _ _ a.2.1 a.2.2.1.symm).1
end LargeSequence

namespace LargeRoute
def slot (role phase i : Nat) :=
  if 1 ≤ role ∧ role ≤ 2 ∧ phase ≤ 2 ∧ i < 1536 then
    if phase = 0 then i
    else if phase = 1 then
      if role = 1 then i else (5*i+1)%1536
    else if role = 1 then (1229*(3070-i))%1536 else (5*((7*i+3)%1536)+1)%1536
  else 1536

theorem bounds (r p i : Nat) :
    slot r p i < 1536 ↔ 1 ≤ r ∧ r ≤ 2 ∧ p ≤ 2 ∧ i < 1536 := by
  unfold slot
  repeat' split
  all_goals omega

theorem first (i : Nat) (h : i < 1536) :
    slot 1 1 i = Visit.block 1536 1 0 i ∧
    1536 + slot 2 1 i = Visit.block 1536 1 1 i := by
  simp [slot,Visit.block,Visit.supported,h]

theorem second (i : Nat) (h : i < 1536) :
    LargeFrame.block (1537 + slot 1 2 i) 2 = Visit.block 1536 2 0 i ∧
    slot 2 2 i = slot 2 1 (Visit.block 1536 2 1 i) := by
  have a : slot 1 2 i < 1536 := (bounds _ _ _).mpr (by omega)
  simp only [LargeFrame.block, ite_eq_right (show ¬1537 + slot 1 2 i ≤ 1536 by omega),
    ite_eq_left (show 1537 + slot 1 2 i ≤ 3072 by omega)]
  simp [slot,Visit.block,Visit.supported,h]
  all_goals omega

theorem distinct (r p i j : Nat) (a : slot r p i < 1536) (e : slot r p i = slot r p j) :
    i = j := by
  have x := (bounds _ _ _).mp a
  have y := (bounds r p j).mp (by omega)
  simp only [slot,ite_eq_left x,ite_eq_left y] at e
  repeat' split at e
  all_goals omega

theorem reads (a : Nat) (es : List Progress.Record)
    (h : es.foldl (Progress.step 1536 a) 1 = 6145) : es.length = 6144 := by
  have t := Progress.prefixCount 1536 a es (by omega)
  omega
end LargeRoute

namespace LargeTrial
def work (f x l setup : Nat) :=
  Authority.remaining 1 1 (Window.deadline 1536 f x l (18000000 - setup)) 0 30000 0

theorem admitWork (f x l setup : Nat) :
    work f x l setup > 0 ↔
    f > 0 ∧ x > 0 ∧ l > 0 ∧ 30000 < 144*f + 288*x + 3*l ∧
    setup + 144*f + 288*x + 3*l ≤ 18000000 := by
  unfold work
  rw [Authority.fit]
  simp [Window.deadline, Window.allowed, Window.required, Authority.valid]
  split <;> omega

theorem wall (f x l setup : Nat) (h : work f x l setup > 0) :
    setup + work f x l setup + 30000 ≤ 18000000 := by
  have a := Window.within 1536 f x l (18000000 - setup)
  have b := (admitWork _ _ _ _).mp h
  have c := Authority.reserve 1 1 (Window.deadline 1536 f x l (18000000 - setup)) 0 30000 0 h
  unfold work at *
  omega

theorem accounting :
    3248 + 16*2 + 16*6 + 3072*96 + 4608*32 = 445744 ∧
    3248 + 16*2 + 16*6 + 4608*32 = 150832 ∧
    3248 + 4608*2103296 = 9691991216 ∧
    3248 + 3072*2103296 = 6461328560 := by decide
end LargeTrial

namespace LargeTrial
def failure (op stage : Nat) :=
  if 1 ≤ op ∧ op ≤ 4608 ∧ 1 ≤ stage ∧ stage ≤ 8 then 8*(op-1)+stage else 0

theorem faultRange (o s : Nat) :
    (failure o s ≠ 0 ↔ 1 ≤ o ∧ o ≤ 4608 ∧ 1 ≤ s ∧ s ≤ 8) ∧ failure o s ≤ 36864 := by
  unfold failure
  split <;> omega

theorem faultUnique (o s p t : Nat) (h : failure o s ≠ 0) (e : failure o s = failure p t) :
    o = p ∧ s = t := by
  have a := (faultRange o s).1.mp h
  have b := (faultRange p t).1.mp (by omega)
  simp only [failure,ite_eq_left a,ite_eq_left b] at e
  omega

theorem progressGroup (o : Nat) (h : 1 ≤ o ∧ o ≤ 4608) (k : o%32 = 0) :
    1 ≤ o/32 ∧ o/32 ≤ 144 ∧ 32*(o/32) = o := by omega
end LargeTrial

namespace LargeTrial
theorem dataWidths :
    4608*2103296 + 3248 < 2^64 ∧ 3072*2103296 > 2^32 ∧
    1536*2097152 + 32*2097152 = 3288334336 := by decide

theorem shutdown (s : FormalMeter.State) (w e l b : Nat) (h : e ≥ w) :
    FormalMeter.step s 1 (w+30000) e 30000 0 l b = (FormalMeter.shut,2) := by
  have a : Authority.remaining 1 1 (w+30000) e 30000 0 = 0 := by
    unfold Authority.remaining Authority.valid
    split <;> omega
  simp [FormalMeter.step,Lane.reserve,a]

theorem rolling (start a b : Nat) (xs ys : List (Nat × Nat))
    (x : Lane.admitted 0 start a xs) (y : Lane.admitted 1 start b ys) :
    (xs.map Prod.snd).sum + (ys.map Prod.snd).sum ≤ 20971520 := by
  have h := Lane.rolling start a b xs ys x y
  omega
end LargeTrial

namespace EvenWrites
def request (lane n : Nat) := if lane = 1 then min n 8192 else n

theorem bound (l n : Nat) : request l n ≤ n ∧ (l = 1 → request l n ≤ 8192) ∧
    (l = 0 → request l n = n) := by
  unfold request
  split <;> omega

theorem spans : 2*request 1 16384 = 16384 ∧ request 1 48 = 48 := by decide

def step (s : FormalMeter.State) (t e l b : Nat) :=
  let p := FormalMeter.step s 1 t e 30000 0 l b
  if p.2 = 1 ∧ l = 1 then
    ({p.1 with data := e+2},p.2)
  else p

theorem data (s : FormalMeter.State) (t e b : Nat) (h : (step s t e 1 b).2 = 1) :
    (step s t e 1 b).1.data = e+2 ∧ (step s t e 1 b).1.ctrl = s.ctrl := by
  have a : (FormalMeter.step s 1 t e 30000 0 1 b).2 = 1 := by
    unfold step at h
    dsimp at h
    split at h <;> exact h
  have c := FormalMeter.commit _ _ _ _ _ _ _ _ a
  simp [step,a,c.2.2.1]

theorem ready (s : FormalMeter.State) (t e b : Nat) (h : (step s t e 1 b).2 = 1) :
    s.data ≤ e ∧ e+2 < t := by
  unfold step FormalMeter.step Lane.reserve Authority.remaining Authority.valid at h
  split at h <;> repeat' split at h
  all_goals simp_all [Lane.closed] <;> omega

theorem gap (s : FormalMeter.State) (t e f b c : Nat)
    (a : (step s t e 1 b).2 = 1) (d : (step (step s t e 1 b).1 t f 1 c).2 = 1) :
    e+2 ≤ f := by
  rw [← (data _ _ _ _ a).1]
  exact (ready _ _ _ _ d).1

theorem control (s : FormalMeter.State) (t e b : Nat) :
    step s t e 0 b = FormalMeter.step s 1 t e 30000 0 0 b := by simp [step]
end EvenWrites

namespace PoolCredit
def request (l n : Nat) := if l = 1 then min n 4096 else n

theorem extent (l n : Nat) : request l n ≤ n ∧ (l = 1 → request l n ≤ 4096) ∧
    (l = 0 → request l n = n) := by
  unfold request
  split <;> omega

theorem fragment : 4*request 1 16384 = 16384 ∧ request 1 48 = 48 := by decide

theorem tick (s : FormalMeter.State) (t e b : Nat)
    (h : (FormalMeter.step s 1 t e 30000 0 1 b).2 = 1) :
    (FormalMeter.step s 1 t e 30000 0 1 b).1.data = e+1 := by
  simpa using (FormalMeter.commit _ _ _ _ _ _ _ _ h).2.2.2

def ack (id pos : Nat) :=
  if 1 ≤ id ∧ id ≤ 7680 ∧ 1 ≤ pos ∧ pos ≤ 2097152 ∧ pos%262144 = 0
  then 65536 + 8*(id-1) + pos/262144 else 0

theorem range (id pos : Nat) :
    (ack id pos ≠ 0 ↔ 1 ≤ id ∧ id ≤ 7680 ∧ 1 ≤ pos ∧ pos ≤ 2097152 ∧ pos%262144 = 0) ∧
    (ack id pos = 0 ∨ 65536 < ack id pos ∧ ack id pos ≤ 126976) := by
  unfold ack
  split <;> omega

theorem unique (i p j q : Nat) (a : ack i p ≠ 0) (b : ack i p = ack j q) :
    i = j ∧ p = q := by
  unfold ack at *
  split at a <;> repeat' split at b
  all_goals omega

theorem bounded (p : Nat) (h : p < 2097152) (a : p%16384 = 0) :
    (p/262144+1)*262144 ≤ 2097152 ∧
    p+16384 ≤ (p/262144+1)*262144 ∧
    (p+16384 = (p/262144+1)*262144 ↔ (p+16384)%262144 = 0) := by omega

theorem controls (n : Nat) :
    3296+256*n+n*8*16 = 3296+384*n ∧ 3296+64*n+2*n*8*16 = 3296+320*n ∧
    445744+3072*8*16 = 838960 ∧ 150832+4608*8*16 = 740656 := by omega
end PoolCredit

namespace HalfMiB
def tag (id p : Nat) :=
  if p%524288 = 0 ∧ PoolCredit.ack id p ≠ 0 then PoolCredit.ack id p + 65536 else 0

theorem boundary (id p : Nat) :
    tag id p ≠ 0 ↔ 1 ≤ id ∧ id ≤ 7680 ∧ 1 ≤ p ∧ p ≤ 2097152 ∧ p%524288 = 0 := by
  have a := PoolCredit.range id p
  unfold tag
  split <;> omega

theorem distinct (i p j q : Nat) (h : tag i p ≠ 0) (e : tag i p = tag j q) :
    i = j ∧ p = q := by
  unfold tag at *
  apply PoolCredit.unique
  · split at h <;> omega
  · split at h <;> repeat' split at e
    all_goals omega

theorem separate (i p j q : Nat) (h : tag i p ≠ 0) :
    tag i p ≠ PoolCredit.ack j q ∧ tag i p ≤ 192512 := by
  have a := PoolCredit.range i p
  have b := PoolCredit.range j q
  unfold tag at *
  split at h <;> split <;> omega

theorem bounded (p : Nat) (h : p < 2097152) (a : p%16384 = 0) :
    (p/524288+1)*524288 ≤ 2097152 ∧ p+16384 ≤ (p/524288+1)*524288 ∧
    (p+16384 = (p/524288+1)*524288 ↔ (p+16384)%524288 = 0) := by omega

theorem controls (n : Nat) :
    3296+256*n+n*4*16 = 3296+320*n ∧ 3296+64*n+2*n*4*16 = 3296+192*n ∧
    445744+3072*4*16 = 642352 ∧ 150832+4608*4*16 = 445744 := by omega
end HalfMiB

namespace LargeDependency

def pick (phase draw : Nat) :=
  if phase < 2 then 1537 + 1536*phase + draw%1536 else 0

theorem target (p d : Nat) (hp : p < 2) :
    let op := pick p d
    1537 ≤ op ∧ op ≤ 4608 ∧ LargeFrame.version op 2 = p+1 ∧
    (if p = 0 then 1536 ≤ LargeFrame.block op 2 ∧ LargeFrame.block op 2 < 3072
     else LargeFrame.block op 2 < 1536) := by
  dsimp only [pick,LargeFrame.version,LargeFrame.block]
  repeat' split
  all_goals omega

def next (state op reply bytes verified : Nat) :=
  if 1537 ≤ op ∧ op ≤ 4608 ∧ op = reply ∧ verified = 1 then
    if state = 1 ∧ bytes = 0 then 2
    else if state = 2 ∧ bytes = 2103296 then 3 else 0
  else 0

theorem release (s o r n v : Nat) :
    next s o r n v = 3 ↔ 1537 ≤ o ∧ o ≤ 4608 ∧ o = r ∧
    v = 1 ∧ s = 2 ∧ n = 2097152 + 128*48 := by
  unfold next
  repeat' split
  all_goals omega

theorem noPayload (o r v : Nat) : next 1 o r 0 v ≠ 3 ∧ next 3 o r 2103296 v = 0 := by
  unfold next
  repeat' split
  all_goals omega

def work (f x l setup : Nat) :=
  let total := 144*f + 144*x + 3*l + 180000
  if 0 < f ∧ 0 < x ∧ 0 < l ∧ setup + total ≤ 18000000 then total - 30000 else 0

theorem ceiling (f x l setup : Nat) (h : work f x l setup ≠ 0) :
    setup + work f x l setup + 30000 ≤ 18000000 ∧
    work f x l setup + 30000 = 3*(48*f+48*x+l+60000) := by
  unfold work at *
  dsimp only at *
  split at h
  · rename_i ok
    rw [ite_eq_left ok]
    omega
  · contradiction

def readTag (i p : Nat) := if HalfMiB.tag i p = 0 then 0 else HalfMiB.tag i p + 262144

theorem disjoint (i p j q : Nat) (h : readTag i p ≠ 0) :
    readTag i p ≠ HalfMiB.tag j q ∧ readTag i p ≤ 454656 := by
  have a : HalfMiB.tag i p ≠ 0 := by unfold readTag at h; split at h <;> omega
  have b := (HalfMiB.separate i p 1 1 a).2
  have c : HalfMiB.tag j q ≤ 192512 := by
    by_cases k : HalfMiB.tag j q = 0
    · omega
    exact (HalfMiB.separate j q 1 1 k).2
  unfold readTag
  split <;> omega

theorem unique (i p j q : Nat) (a : readTag i p ≠ 0) (h : readTag i p = readTag j q) :
    i = j ∧ p = q := by
  unfold readTag at *
  apply HalfMiB.distinct
  · split at a <;> omega
  · split at a <;> repeat' split at h
    all_goals omega

theorem totals :
    3248+32+64+3072*96+3072*32+2*48+1538*64 = 495088 ∧
    3248+32+64+3072*32+2*64+3072*64 = 298384 ∧
    3248+3072*2103296 = 6461328560 ∧ 3248+1538*2103296 = 3234872496 := by decide
end LargeDependency

namespace ProviderLoss

def fits (blocks durable : Nat) :=
  0 < blocks ∧ durable ≤ 1 ∧ blocks * (1 + durable) ≤ 3072

theorem capacity : fits 3072 0 ∧ ¬ fits 3072 1 := by
  unfold fits
  omega

def lost (epoch reply cursor id : Nat) :=
  if 0 < epoch ∧ epoch = reply ∧ cursor = 1537 ∧ 1536 ≤ id ∧ id < 3072
  then 1 else 0

theorem extent (g r c i : Nat) : lost g r c i = 1 ↔
    0 < g ∧ g = r ∧ c = 1537 ∧ 1536 ≤ i ∧ i < 3072 := by
  unfold lost
  split <;> omega

theorem sealed (g o : Nat) (hg : 0 < g) (ho : 1 ≤ o ∧ o ≤ 1536) :
    lost g g 1537 (LargeFrame.block o 1) = LargeFrame.version o 1 ∧
    lost g g 1537 (o-1) = 0 := by
  unfold lost LargeFrame.block LargeFrame.version
  repeat' split
  all_goals omega

theorem totals :
    3248+48+3072*96+1536*32 = 347360 ∧
    3248+48+1536*96 = 150752 ∧ 150752+16 = 150768 ∧
    3248+1536*2103296 = 3230665904 ∧
    (3072-1536)*2097152 = 3221225472 := by decide

end ProviderLoss

namespace Grain

def width (k : Nat) := if k = 1 then 4096 else if k = 2 then 65536
  else if k = 3 then 262144 else if k = 4 then 2097152 else 0

theorem aligned (k : Nat) (h : 1 ≤ k ∧ k ≤ 4) :
    4096 ≤ width k ∧ width k % 4096 = 0 ∧ 2097152 % width k = 0 := by
  unfold width
  repeat' split
  all_goals first | omega | decide

def target (k streak useful fetched extra cap saved pressure : Nat) :=
  if 4*useful < fetched ∨ cap < extra then max 1 (k-1)
  else if streak = 1 ∧ 3*fetched ≤ 4*useful ∧ 0 < saved ∧ pressure = 0
  then min 4 (k+1) else k

theorem neighbor (k h u f e b s p : Nat) (hk : 1 ≤ k ∧ k ≤ 4) :
    let t := target k h u f e b s p
    1 ≤ t ∧ t ≤ 4 ∧ t ≤ k+1 ∧ k ≤ t+1 := by
  unfold target
  split
  · omega
  split <;> omega

theorem rise (k h u f e b s p : Nat) (hk : 1 ≤ k) (hf : 0 < f) :
    k < target k h u f e b s p ↔
    k < 4 ∧ h = 1 ∧ 3*f ≤ 4*u ∧ e ≤ b ∧ 0 < s ∧ p = 0 := by
  unfold target
  split
  · omega
  split <;> omega

theorem fall (k h u f e b s p : Nat) (hk : k ≤ 4) :
    target k h u f e b s p < k ↔ 1 < k ∧ (4*u < f ∨ b < e) := by
  unfold target
  split
  · omega
  split <;> omega

def commit (k t busy cancelled : Nat) :=
  if busy = 0 ∧ cancelled = 0 then t else k

theorem drained (k t busy cancelled : Nat) :
    commit k t busy cancelled ≠ k ↔ busy = 0 ∧ cancelled = 0 ∧ t ≠ k := by
  unfold commit
  split <;> omega

theorem counters (u f : Nat) (h : u ≤ f ∧ f ≤ 256*2097152) :
    4*u ≤ 2147483648 ∧ 3*f ≤ 1610612736 := by omega

def ready (busy cancelled pressure : Nat) :=
  if busy = 0 ∧ cancelled = 0 ∧ pressure = 0 then 1 else 0

def remember (k t u f e b busy cancelled pressure : Nat) :=
  if ready busy cancelled pressure = 1 ∧ k = t ∧ 3*f ≤ 4*u ∧ e ≤ b then 1 else 0

theorem history (k t u f e b busy cancelled pressure : Nat) :
    remember k t u f e b busy cancelled pressure = 1 ↔
    busy = 0 ∧ cancelled = 0 ∧ pressure = 0 ∧ k = t ∧ 3*f ≤ 4*u ∧ e ≤ b := by
  unfold remember ready
  repeat' split
  all_goals omega

theorem noPrefetch (busy cancelled pressure : Nat) (hp : 0 < pressure) :
    ready busy cancelled pressure = 0 := by
  unfold ready
  split <;> omega

end Grain

namespace PagePair

def swap (a b i : Nat) := if i = a then b else if i = b then a else i

theorem involution (a b i : Nat) : swap a b (swap a b i) = i := by
  unfold swap
  repeat' split
  all_goals omega

theorem exclusive (a b i j : Nat) (h : swap a b i = swap a b j) : i = j := by
  rw [← involution a b i, h, involution]

abbrev valid (pos epoch version loans flags policy last pending ticket : Nat) :=
  pos < 1572864 ∧ 0 < epoch ∧ epoch < 4294967295 ∧ 0 < version ∧ loans = 0 ∧
  (flags = 1 ∨ flags = 3) ∧ 0 < policy ∧ last < ticket ∧ pending = ticket

def publish (pos epoch version loans flags policy last pending ticket peer other verified cancel : Nat) :=
  if valid pos epoch version loans flags policy last pending ticket ∧
    other < 4294967295 ∧ peer < 1572864 ∧ (pos < 786432 ↔ 786432 ≤ peer) ∧ verified = 1 ∧ cancel = 0
  then (peer,max epoch other+1,version,ticket,0)
  else (pos,epoch,version,last,pending)

theorem cancelled (p e v l f r a m t q z h : Nat) :
    publish p e v l f r a m t q z h 1 = (p,e,v,a,m) := by
  simp [publish]

theorem committed (p e v l f r a m t q z h c : Nat)
    (ok : (publish p e v l f r a m t q z h c).1 ≠ p) :
    publish p e v l f r a m t q z h c = (q,max e z+1,v,t,0) ∧
    max e z+1 ≤ 4294967295 ∧ l = 0 ∧ a < t ∧ m = t ∧ h = 1 ∧ c = 0 := by
  unfold publish valid at *
  split at ok
  · rename_i yes
    rw [ite_eq_left yes]
    exact ⟨rfl,by omega,by omega,by omega,by omega,by omega,by omega⟩
  · exact False.elim (ok rfl)

theorem stale (p e v l f r a m t q z h c : Nat) (old : t ≤ a) :
    publish p e v l f r a m t q z h c = (p,e,v,a,m) := by
  unfold publish valid
  split <;> first | rfl | omega

theorem budget :
    3072*512 = 1572864 ∧ 1572864*(32+32) + 33554432 = 134217728 ∧
    786432*4096 = 3221225472 := by decide

end PagePair

namespace PageFixture

def mate (i : Nat) := if i < 512 then i+512 else i-512

theorem pairing (i : Nat) (hi : i < 1024) :
    mate i < 1024 ∧ mate (mate i) = i ∧ mate i ≠ i ∧ mate i % 512 = i % 512 := by
  unfold mate
  repeat' split
  all_goals omega

def physical (p : Nat) := if p < 512 then p else p-786432+512

theorem compact (p : Nat) (h : p < 512 ∨ (786432 ≤ p ∧ p < 786944)) :
    physical p < 1024 ∧ (physical p < 512 ↔ p < 512) := by
  unfold physical
  split <;> omega

def base (i w : Nat) := i - i%w

theorem interval (i w : Nat) (hi : i < 1024)
    (hw : w = 1 ∨ w = 16 ∨ w = 64 ∨ w = 512) :
    base i w ≤ i ∧ i < base i w+w ∧ base i w+w ≤ 1024 ∧
    base i w / 512 = (base i w+w-1)/512 := by
  unfold base
  rcases hw with rfl|rfl|rfl|rfl <;> omega

theorem payload (p b : Nat) (hp : p < 1024) (hb : b < 4096) :
    p*4096+b < 4194304 ∧ (p*4096+b)/4096 = p ∧ (p*4096+b)%4096 = b := by omega

theorem untouched (a b i : Nat) (ha : i ≠ a) (hb : i ≠ b) :
    PagePair.swap a b i = i := by simp [PagePair.swap,ha,hb]

end PageFixture

namespace HostBacking

def policy (events matched pinned removed : Nat) :=
  if events = 1 ∧ matched = 1 ∧ pinned = 1 ∧ removed = 1 then 1 else 0

theorem unique (e m p r : Nat) :
    policy e m p r = 1 ↔ e = 1 ∧ m = 1 ∧ p = 1 ∧ r = 1 := by
  unfold policy
  split <;> omega

def covered (ok pages touched tracked bad gaps : Nat) :=
  if ok = 1 ∧ pages = 802816 ∧ touched = pages ∧ tracked = pages ∧ bad = 0 ∧ gaps = 0
  then pages*4096 else 0

theorem complete (o p t n b g : Nat) :
    covered o p t n b g = 3288334336 ↔
    o = 1 ∧ p = 802816 ∧ t = p ∧ n = p ∧ b = 0 ∧ g = 0 := by
  unfold covered
  split <;> omega

theorem partialTrace (o p t n b g : Nat) (h : n < p ∨ g ≠ 0) :
    covered o p t n b g = 0 := by
  unfold covered
  split <;> omega

end HostBacking

namespace PageScan

def good (flags : Nat) := if flags = 129 then 1 else 0

theorem flags (v : Nat) (h : v < 256) :
    good v = 1 ↔ v/128 = 1 ∧ v%2 = 1 ∧ (v/2)%64 = 0 := by
  unfold good
  split <;> omega

def advance (index count : Nat) :=
  if index < 802816 ∧ index%512 = 0 ∧ count = 512 then index+count else 0

theorem block (i n : Nat) (h : advance i n ≠ 0) :
    advance i n = i+512 ∧ i+512 ≤ 802816 ∧ (i+512)%512 = 0 := by
  unfold advance at *
  split at h
  · rename_i yes
    rw [ite_eq_left yes]
    omega
  · contradiction

theorem complete (i : Nat) (h : i < 1568) :
    advance (512*i) 512 = 512*(i+1) ∧ 1568*512*4096 = 3288334336 := by
  unfold advance
  split <;> omega

theorem extent (a i : Nat) (ha : a < 18446744073709551616) (hi : i < 802816) :
    (a/4096 + i)*8 + 4096 < 9223372036854775807 := by omega

end PageScan

namespace LiveWithdrawal

def lost (role cursor block : Nat) :=
  if block < 1536 ∧ (role = 1 ∨ role = 2) ∧ cursor = role*1536+1 then role else 0

theorem exact (r c i : Nat) :
    lost r c i ≠ 0 ↔ i < 1536 ∧ (r = 1 ∨ r = 2) ∧ c = r*1536+1 := by
  unfold lost
  split <;> omega

theorem initial (i : Nat) (h : i < 1536) :
    lost 1 1537 i = 1 ∧ lost 1 1537 (LargeFrame.block (i+1) 1) = 0 := by
  unfold lost LargeFrame.block
  repeat' split
  all_goals omega

theorem updated (i : Nat) (h : i < 1536) :
    lost 2 3073 (LargeFrame.block (1537+i) 1) = 2 ∧
    lost 2 3073 (LargeFrame.block (1537+i) 2) = 0 := by
  unfold lost LargeFrame.block
  repeat' split
  all_goals omega

def success (start last release written checked count : Nat) :=
  if start ≤ last ∧ last ≤ release ∧ release ≤ written ∧ written ≤ checked ∧
    last-start ≤ 1000000000 ∧ written-start ≤ 5000000000 ∧ count = 3221225472
  then 1 else 0

theorem deadline (a b c d e n : Nat) :
    success a b c d e n = 1 ↔
    a ≤ b ∧ b ≤ c ∧ c ≤ d ∧ d ≤ e ∧ b ≤ a+1000000000 ∧ d ≤ a+5000000000 ∧
    n = 1536*2097152 := by
  unfold success
  split <;> omega

theorem bytes :
    347360 + 16 = 347376 ∧ 150752 + 16 = 150768 ∧
    347360 + 32 + 1536*96 + 16 = 494864 ∧ 150752+32+1536*96+16 = 298256 := by decide

end LiveWithdrawal

namespace Integrity

def action (directory length version digest copy permission checked : Nat) :=
  if directory ≠ 1 then 0
  else if length = 2097152 ∧ version = 2 ∧ digest = 1 then 1
  else if copy = 2 ∧ permission = 1 ∧ checked = 1 then 2 else 0

theorem delivery (d l v h c p k : Nat) :
    action d l v h c p k = 1 ↔ d = 1 ∧ l = 2097152 ∧ v = 2 ∧ h = 1 := by
  unfold action
  repeat' split
  all_goals omega

theorem repair (d l v h c p k : Nat) :
    action d l v h c p k = 2 ↔ d = 1 ∧ (l ≠ 2097152 ∨ v ≠ 2 ∨ h ≠ 1) ∧
        c = 2 ∧ p = 1 ∧ k = 1 := by
  unfold action
  repeat' split
  all_goals omega

theorem ambiguity (l v h c p k : Nat) : action 0 l v h c p k = 0 := by
  simp [action]

def index (phase fault source : Nat) := 20*phase+4*fault+source

theorem unique (a b c x y z : Nat) (hb : b < 5) (hy : y < 5)
    (hc : c < 4) (hz : z < 4) (h : index a b c = index x y z) :
    a = x ∧ b = y ∧ c = z := by
  unfold index at h
  omega

theorem binding (i : Nat) (hi : i < 80) :
    LargeFrame.block (1537+i) 1 = i ∧ LargeFrame.version (1537+i) 1 = 2 ∧
    index (i/20) ((i/4)%5) (i%4) = i := by
  unfold LargeFrame.block LargeFrame.version index
  repeat' split
  all_goals omega

theorem traffic : 60 + 16 = 76 ∧ 3248+76*2103296 = 159853744 ∧
    3248+32+80*96+(80+20)*16 = 12560 ∧ 3248+32+76*64+(60+40)*16 = 9744 := by decide

def report (phase expected observed : Nat) :=
  if phase < 4 then (if phase = 0 then 1 else 2, if expected = observed then 22 else 23)
  else (0,0)

theorem notice (p i j : Nat) (h : p < 4) :
    ((report p i j).1 = 1 ↔ p = 0) ∧ ((report p i j).2 = 23 ↔ i ≠ j) := by
  unfold report
  simp [h]

theorem mismatch (x y : Nat) (h : x ≠ y) (b v d c a k : Nat) :
    action (if x = y then 1 else 0) b v d c a k = 0 := by
  simp [h,action]

end Integrity

namespace Scrub

def view (stage directory permission verified : Nat) :=
  if Replica.advance stage verified = 4 ∧ Replica.action directory permission verified 0 2 0 0 = 1
  then 2097152 else 0

theorem extent (s d p v : Nat) : view s d p v = 2097152 ↔
    s = 3 ∧ d = 1 ∧ p = 1 ∧ v = 1 := by
  unfold view Replica.advance Replica.action
  repeat' split
  all_goals omega

theorem frozen (s d p v : Nat) : view (Replica.advance s 0) d p v = 0 := by
  simp [view,Replica.advance]

def due (start now : Nat) := if start ≤ now ∧ now-start ≥ 100000000 then 1 else 0

theorem interval (s n : Nat) : due s n = 1 ↔ s+100000000 ≤ n := by
  unfold due
  split <;> omega

theorem fallback (m p ready version checked : Nat) :
    Replica.action m p 0 ready 2 version checked = 2 ↔
    m = 1 ∧ p = 1 ∧ ready = 1 ∧ version = 2 ∧ checked = 1 := by
  rw [Replica.retry]
  omega

end Scrub

namespace PageTrace

def seed (n : Nat) := (2*n*n + 65537*n + 2139119) % 4194304

def cluster (n : Nat) :=
  if n%10 = 9 then 419430 + seed n % 3774874 else seed n % 419430

def address (t n : Nat) :=
  if t = 0 then n%1024*4096
  else if t = 1 then (1023-n%1024)*4096
  else if t = 3 then cluster n
  else if t = 4 then (seed n % 1023)*4096+4095
  else if t = 6 then (cluster n + (if n < 640 then 0 else 2097152)) % 4194304
  else seed n

def width (t : Nat) := if t < 2 then 4096 else if t = 4 then 2 else 1
def write (t n : Nat) := t = 4 ∨ (t = 5 ∧ n%10 < 3) ∨ t = 7

theorem arithmetic (n : Nat) (hn : n < 1280) :
    2*n*n + 65537*n + 2139119 < 4294967296 := by
  have h := Nat.mul_le_mul (Nat.mul_le_mul_left 2 (show n ≤ 1279 by omega))
    (show n ≤ 1279 by omega)
  omega

theorem extent (n : Nat) : seed n < 4194304 := Nat.mod_lt _ (by decide)

theorem hot (n : Nat) : cluster n < 4194304 ∧ (cluster n < 419430 ↔ n%10 ≠ 9) := by
  unfold cluster
  split <;> omega

theorem bounded (t n : Nat) : address t n + width t ≤ 4194304 := by
  have := extent n
  have := (hot n).1
  unfold address width
  repeat' split
  all_goals omega

theorem crosses (n : Nat) :
    address 4 n % 4096 = 4095 ∧ address 4 n / 4096 < 1023 ∧ width 4 = 2 := by
  simp [address,width]
  <;> omega

theorem mix (n : Nat) : write 5 n ↔ n%10 < 3 := by simp [write]

theorem windows : 1280 = 5*256 ∧ 1280 = 128*10 ∧ 640*2 = 1280 := by decide

end PageTrace

namespace ReplayRange

def span (a b : Nat) := min b (4096-a%4096)

theorem piece (a b : Nat) (h : a+b ≤ 4194304) (hb : 0 < b) :
    0 < span a b ∧ span a b ≤ b ∧ a/4096 < 1024 ∧
    a%4096 + span a b ≤ 4096 ∧ a + span a b ≤ 4194304 := by
  unfold span
  omega

theorem remainder (a b : Nat) (hb : b ≤ 4096)
    (hs : span a b < b) :
    (a+span a b)%4096 = 0 ∧ (a+span a b)/4096 = a/4096+1 ∧
    span (a+span a b) (b-span a b) = b-span a b := by
  unfold span at *
  omega

theorem edit (i pos x : Nat) (old : Nat → Nat) (h : i ≠ pos) :
    (if i = pos then x else old i) = old i := by simp [h]

theorem useOnce (useful fetched count : Nat) (h : useful+count ≤ fetched)
    (hf : fetched ≤ 536870912) :
    useful+count ≤ 536870912 ∧ 4*(useful+count) < 4294967296 ∧
    fetched-(useful+count)+(useful+count) = fetched := by omega

theorem total (requests swaps : Nat) (r : requests ≤ 1280)
    (s : swaps ≤ requests*2*512) :
    swaps + 5 < 4294967296 ∧ swaps*4096*2 < 18446744073709551616 := by omega

theorem bit (offset : Nat) (h : offset < 4096) :
    offset / 8 < 512 ∧ offset % 8 < 8 ∧ offset / 8*8 + offset%8 = offset := by omega

end ReplayRange

namespace PageWire

def ticket (trace op part : Nat) := 1 + trace*2560 + op*2 + part

theorem unique (t n p u m q : Nat) (hn : n < 1280) (hm : m < 1280)
    (hp : p < 2) (hq : q < 2) :
    ticket t n p = ticket u m q ↔ t = u ∧ n = m ∧ p = q := by
  unfold ticket
  omega

theorem bound (t n p : Nat) (ht : t < 8) (hn : n < 1280) (hp : p < 2) :
    1 ≤ ticket t n p ∧ ticket t n p ≤ 20480 := by
  unfold ticket
  omega

theorem slots (i : Nat) (h : i < 512) :
    i*4096+4096 ≤ 2097152 ∧
    2097152+i*4096+4096 ≤ 4194304 ∧ 4194304+i*4096+4096 ≤ 6291456 := by omega

def commit (sent received localOK remoteOK : Nat) :=
  if sent = 1 ∧ received = 1 ∧ localOK = 1 ∧ remoteOK = 1 then 1 else 0

theorem stop (s r l p : Nat) : commit s r l p = 1 ↔
    s = 1 ∧ r = 1 ∧ l = 1 ∧ p = 1 := by simp [commit]

theorem frame (count trips : Nat) (hc : count ≤ 512*trips) (ht : trips ≤ 20480) :
    count*4096+16*trips+3248 < 18446744073709551616 ∧
    16*trips+3280 < 4294967296 := by omega

theorem rank : (256*50+99)/100 = 128 ∧ (256*95+99)/100 = 244 ∧
    (256*99+99)/100 = 254 := by decide

end PageWire

namespace LocalTouch

def threshold (idle busy : Nat) :=
  if busy ≤ idle then 1
  else if busy-idle ≤ 5000000 ∨ busy-idle ≤ idle/10 then 1 else 0

theorem exact (i b : Nat) : threshold i b = 1 ↔ b ≤ i + max 5000000 (i/10) := by
  unfold threshold
  repeat' split
  all_goals omega

theorem rank : (100*95+99)/100 = 95 ∧ 94+1 = 95 ∧ 99+1 = 100 := by decide

theorem address (i : Nat) (h : i < 4096) :
    2097152 ≤ 2097152+i*4096 ∧ 2097152+i*4096+4096 ≤ 18874368 := by omega

theorem complete (s e a b : Nat) (h : s ≤ a ∧ a ≤ b ∧ b ≤ e) :
    b-a ≤ e-s ∧ s ≤ b ∧ a ≤ e := by omega

theorem traffic : 3248 + 101*2097152 = 211815600 ∧
    3248 + 16*103 = 4896 := by decide

end LocalTouch

namespace HostReturn

def grant (locked ready command : Nat) :=
  if locked = 3288334336 ∧ ready = 1 ∧ command = 82 then 1 else 0

theorem exact (b r c : Nat) : grant b r c = 1 ↔
    b = 3288334336 ∧ r = 1 ∧ c = 82 := by simp [grant]

def observed (initial current free available : Nat) :=
  if initial ≥ current ∧ initial-current ≥ 3221225472 ∧
    available ≥ free ∧ available-free ≥ 3221225472 then 1 else 0

theorem both (a b c d : Nat) : observed a b c d = 1 ↔
    b+3221225472 ≤ a ∧ c+3221225472 ≤ d := by
  unfold observed
  split <;> omega

theorem three (a b c : Nat) (ha : a ≤ 1) (hb : b ≤ 1) (hc : c ≤ 1) :
    a+b+c = 3 ↔ a = 1 ∧ b = 1 ∧ c = 1 := by omega

theorem sizes : 4*822083584 = 3288334336 ∧ 192*16777216 = 3221225472 ∧
    3288334336-3221225472 = 67108864 := by decide

theorem segment (i : Nat) (h : i < 192) :
    i*16777216+16777216 ≤ 3221225472 ∧ i+1 ≤ 255 := by omega

end HostReturn
