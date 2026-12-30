import Std
namespace Mapping

inductive Field where
  | mode | pid | epoch | base | need | owner | observed | lo | hi | count
  | page | size | rss | anon | locked | swap | file | shared | ksm | flags
  deriving DecidableEq

open Field
abbrev Sample := Field → Nat

inductive Test where
  | eq (a b : Field)
  | constEq (a : Field) (v : Nat)
  | positive (a : Field)
  | aligned
  | span

def test (s : Sample) : Test → Bool
  | .eq a b => s a == s b
  | .constEq a n => s a == n
  | .positive a => s a > 0
  | .aligned => s base % 4096 == 0
  | .span => s lo < s hi && s hi - s lo == s need

def checks (m n : Nat) : List Test :=
  [.constEq mode m, .constEq need n, .positive pid, .positive epoch, .positive base,
   .eq owner pid, .eq observed epoch, .eq lo base, .constEq count 1, .constEq page 4096,
   .aligned, .span, .eq size need, .eq rss need, .eq anon need, .eq locked need,
   .constEq swap 0, .constEq file 0, .constEq shared 0, .constEq ksm 0, .constEq flags 63]

def small := checks 0 16777216
def full := checks 1 822083584
def probe (s : Sample) := small.all (test s)
def pool (s : Sample) := full.all (test s)
def verdict (s : Sample) := if probe s then 1 else if pool s then 2 else 0

def valid (s : Sample) (m n : Nat) : Prop :=
  s mode = m ∧ s need = n ∧ 0 < s pid ∧ 0 < s epoch ∧ 0 < s base ∧
  s owner = s pid ∧ s observed = s epoch ∧ s lo = s base ∧ s count = 1 ∧
  s page = 4096 ∧ s base % 4096 = 0 ∧ s lo < s hi ∧ s hi = s lo + s need ∧
  s size = n ∧ s rss = n ∧ s anon = n ∧ s locked = n ∧
  s swap = 0 ∧ s file = 0 ∧ s shared = 0 ∧ s ksm = 0 ∧ s flags = 63

theorem refinement (s : Sample) (m n : Nat) :
    (checks m n).all (test s) = true ↔ valid s m n := by
  simp [valid,checks,test]
  intros; omega

theorem exclusive (s : Sample) (h : pool s) : probe s = false := by
  have a := (refinement s 1 822083584).mp h
  cases b : probe s
  · rfl
  · have c := (refinement s 0 16777216).mp b
    have := a.1
    have := c.1
    omega

theorem exactProbe (s : Sample) : verdict s = 1 ↔ valid s 0 16777216 := by
  rw [← refinement]
  change verdict s = 1 ↔ probe s = true
  cases p : probe s <;> cases q : pool s <;> simp [verdict,p,q]

theorem exactPool (s : Sample) : verdict s = 2 ↔ valid s 1 822083584 := by
  rw [← refinement]
  change verdict s = 2 ↔ pool s = true
  cases h : pool s
  · cases p : probe s <;> simp [verdict,p,h]
  · simp [verdict,h,exclusive s h]

theorem exactDeny (s : Sample) :
    verdict s = 0 ↔ probe s = false ∧ pool s = false := by
  cases p : probe s <;> cases q : pool s <;> simp [verdict,p,q]

theorem accepted (s : Sample) (h : verdict s ≠ 0) :
    valid s 0 16777216 ∨ valid s 1 822083584 := by
  rw [← exactProbe, ← exactPool]
  unfold verdict at *
  split <;> simp_all

theorem matching (s : Sample) (h : verdict s ≠ 0) :
    s pid = s owner ∧ s observed = s epoch ∧ 0 < s epoch ∧
    s count = 1 ∧ s base = s lo ∧ s hi = s base + s need := by
  rcases accepted s h with a | a <;> unfold valid at a <;> omega

theorem bytes (s : Sample) (h : verdict s ≠ 0) :
    s size = s need ∧ s rss = s need ∧ s anon = s need ∧ s locked = s need ∧
    s swap + s file + s shared + s ksm = 0 ∧ s flags = 63 := by
  rcases accepted s h with a | a <;> unfold valid at a <;> omega

theorem oneByte (s : Sample) (h : s locked + 1 = s need) : verdict s = 0 := by
  by_cases g : verdict s = 0
  · exact g
  have := bytes s g
  omega

theorem onePage (s : Sample) (h : s rss + 4096 = s need) : verdict s = 0 := by
  by_cases g : verdict s = 0
  · exact g
  have := bytes s g
  omega

theorem noWrap (s : Sample) (h : s hi ≤ 18446744073709551615)
    (g : verdict s ≠ 0) : s base + s need ≤ 18446744073709551615 := by
  have := matching s g
  omega

def sample (m n : Nat) : Sample
  | .mode => m
  | .pid | .owner => 7
  | .epoch | .observed => 2
  | .base | .lo | .page => 4096
  | .hi => 4096+n
  | .count => 1
  | .need | .size | .rss | .anon | .locked => n
  | .flags => 63
  | _ => 0

theorem diagnostic : verdict (sample 0 16777216) = 1 := by decide
theorem production : verdict (sample 1 822083584) = 2 := by decide
theorem wrongSize : verdict (sample 1 16777216) = 0 := by decide
end Mapping
