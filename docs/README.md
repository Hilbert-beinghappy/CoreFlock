# CoreFlock

CoreFlock aims to share spare computing capacity while each machine keeps control of its own resources. The first component is a C17 state machine for fixed-size slots. It decides when a reservation can become a live allocation and when a slot may be reused.

See the [slot protocol and trace format](m1-slot.md), [C interface](../include/cf_slot.h) and [Lean model](../proof/Ledger.lean). This component manages metadata. No network service, physical memory allocator or GPU workload ships with it.

## Reproduce the checks

Use a fresh, offline Linux AMD64 Docker workspace per batch. In the proof container, provide Lean 4.37.1 with Lake and Std, Bash and GNU command-line tools. Run `bash verification/lean.sh` from the repository root. The verifier builds without a prior Lake cache, checks [the theorem inventory](../verification/theorems.txt), rejects an early-release claim and compares each step with an independently prepared trace.

For the C container, use GCC 13.3.0, Clang 18.1.3, compiler-rt, GNU binutils and the pinned [WP](../tools/verification/wp/README.md) and [CBMC](../tools/verification/cbmc/README.md) tools. Run `bash verification/c.sh` only after the generated rules and trace match [the ACSL reference](../verification/slot.acsl) and [the expected result](../tests/ledger/expected.txt). The C checks require a non-root user, writable batch directory and isolated temporary space.

The tested sequence is `bash tools/verification/ci BATCH_ID`. Use a fresh identifier per attempt. It sends explicit inputs, checks the proof output against the C contract and compares file hashes again before and after the C build. A failed or incomplete command blocks the batch. Raw evidence stays in the controlled workspaces and local logs under `.local/verification/`.

Remote transport is site-specific. Set `COREFLOCK_REMOTE` to a trusted Bash adapter or provide `tools/build/remote` locally. It takes a role (`lean` or `c`) followed by `put` or `sh`. The first must extract the tar stream into the role's persistent workspace without overwriting files. The second must execute standard input as a Bash script in that same workspace and propagate its exit status. The operator must approve the source, enforce isolation and restrict the workspace. Never run unreviewed pull requests with access to workstations.

## Evidence for the fixed-slot kernel

Batch `slot-ci-01` ran in separate Linux AMD64 containers. The SHA-256 of the ordered input manifest was `cd022190a4e91caf8dffc2c282f87b1b2e64c9430f7b6cba4df5af81724c9369`.

| Check | Observed result |
|---|---|
| Lean 4 | 33 listed theorems checked, including a reachable successful allocation, refusal, hazard retention and conditional recovery |
| C17 | GCC and Clang, each in Debug and Release, matched all 43 steps and all 14 fields per step |
| Frama-C WP | All 73 [listed obligations](../verification/wp-goals.txt) proved, including memory access and write frames |
| CBMC | 55 single-step and 50 recovery properties passed, with 14 and 9 reachability witnesses. One writer, two slots for the single step, one for recovery, unwind bound 5 with assertions |
| Dynamic checks | ASan, UBSan, LSan and TSan each completed the trace and detected its separate known-bad fixture |
| Deliberate defects | Missing charge, incorrect rollback, adjacent-byte write and stale generation each violated the expected assertions. A changed refusal frame failed the generated-contract comparison |

The first proof attempts included tactic errors and a timeout. A first C run exposed incomplete WP dependencies and interfering sanitizer settings. The subsequent field-by-field frame timed out for a whole-struct assignment. The final frame names that same single 16-byte object, with offsets and absence of padding checked on the tested ABI. TSan had nine startup layout conflicts on the trace and three on its control before reaching application code. Only this specific startup failure is retried, with a fixed cap and separate logs. The deliberately false WP frame timed out. Its falsity follows from the checked `refusalWitness` example, independently of that timeout.

## What is proved

| C function | Return sites | Correspondence |
|---|---:|---|
| `destination` | 17 | `routeRefines` covers the seven phases and all action values. The function has no side effects |
| `valid_tag` | 4 | `tagRefines` checks identity, counter limits and length. The function has no side effects |
| `cf_step` | 2 | `relationExact` and `clausesExact` connect the decision, refusal frame and complete post-state to `step`. One assignment publishes the new state under exclusive access |

The input slot must be initialized, valid, exclusively owned and in the current pool epoch. The zero initializer represents the empty state. A caller must verify current authorization, bind reconciliation evidence to the current quarantine episode, reject duplicate evidence and perform physical cleanup. A repeated quarantine within the same operation does not change the generation or sequence number.

The Lean kernel checks the logical relation. Translation of its clauses to ACSL text, the C layout and preprocessing model, Frama-C, Qed, Why3, Z3, CBMC and the compiler remain part of the trust boundary. The checks do not certify machine code, an external allocator, cross-thread ownership transfer, ARM64 or the complete system.
