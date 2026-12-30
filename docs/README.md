# CoreFlock

## C17 source and static library

Start with the [memory core](../src/), its [public headers](../include/) and the [worker code](../worker/). Follow a reservation through [cf_step](../src/cf_slot.c) and the [ledger replay](../tests/ledger/replay.c). See the [resident C process](../worker/resident.c). For the two-channel protocol see [pair validation](../worker/cf_pair.c), [HELLO checks](../worker/cf_hello.c) and the [record test driver](../tests/record/replay.c).

From the checkout root on Linux with Bash, GCC 13 and GNU binutils, choose a fresh output directory and run the [build script](../verification/library/build.sh).

```sh
CC=gcc-13 CF_REPLAY=1 bash verification/library/build.sh build-c17
gcc-13 -std=c17 -Ibuild-c17/include tests/ledger/replay.c build-c17/libcoreflock.a -o build-c17/example
build-c17/example < tests/ledger/events.txt > build-c17/example.out
cmp tests/ledger/expected.txt build-c17/example.out
```

Include `<coreflock.h>` from the output include directory or use individual headers. Link the archive after your objects. The build checks archive membership and exported functions. Omit `CF_REPLAY=1` to skip the linked test suites. Building the library requires no Lean installation. The proof and sanitizer checks below run separately.

The trial action enum now uses the tag `enum cf_trial_action` so it can coexist with the slot API. Callers naming the old trial tag must update it. Enumerator values and function signatures are unchanged.

## Implementation status

The [read-only CLI](../cli/preview.c) checks [admission requests](m2-preview.md) against an owner-supplied snapshot. The [single-job worker](../cli/job.c) accepts [page tests and status queries](m2-job.md).

Before combining worker capacity use [cf_site_distinct](../worker/cf_site.c) to check [physical placement](m2-site.md). Check [job admission](m2-admission.md) with [cf_admit](../worker/cf_admission.c) before reading input. Use [cf_digit](../worker/cf_decimal.c) for [lossless decimal fields](m2-decimal.md). Use [cf_visit](../worker/cf_visit.c) for the [two-pass block order](m2-visit.md). Check [completion records](m2-progress.md) with [cf_progress](../worker/cf_progress.c). Size the [trial window](m2-window.md) with [cf_window](../worker/cf_window.c). Reserve cleanup time before the [owner cutoff](m2-authority.md) with [cf_authority](../worker/cf_authority.c). Use [cf_lane](../worker/cf_lane.c) to reserve [formal M2 sends](m2-lane.md). Track [exchange decisions](m2-decision.md) with [cf_decision](../worker/cf_decision.c). The C17 archive exports 30 functions across 25 module headers.

The [two-host measurements](m2-duplex.md) use the [C test supervisor](../tests/duplex/peer.c) and [object transfer loops](../tests/duplex/objects.h). The supervisor connects the resident process to authenticated control and data streams.

CoreFlock aims to share spare computing capacity while each machine keeps control of its own resources. The current C17 core handles [slot accounting](m1-slot.md), [byte ranges](m1-range.md), [lease transfers](m1-lease.md), [byte access](m1-bytes.md), [managed cells](m1-cell.md) and [last use](m1-use.md). The [integrated checks](m1-amd64.md) cover these components on Linux AMD64 in Docker. Distributed RAM, GPU execution and the cluster CLI remain pending.

Each change to a core starts with a Lean specification, examples and a check of theorem dependencies. The C checks cover the source contracts, bounded properties, a comparison with the executable model and separate sanitizer runs. Local controllers must supply authenticated receipts, ordered events and exclusive access. The tests use controlled inputs for those assumptions.

## Reproduce the checks

To check the [published input manifest](m1-amd64.sha256) from this revision, run `shasum -a 256 -c docs/m1-amd64.sha256` at the repository root. With the two approved Docker workers configured, run `bash tools/verification/m1-ci BATCH_ID` followed by `bash tools/verification/report BATCH_ID`. Use a fresh identifier of 1 to 38 ASCII letters, digits, underscores or hyphens, starting with a letter or digit. A complete run checks the six modules, three scenarios and combined linkage. The report rejects incomplete runs and rechecks both the inputs and the collected logs. It summarizes local evidence and does not issue a release decision.

Use a fresh, offline Linux AMD64 Docker workspace per batch. In the proof container, provide Lean 4.37.1 with Lake and Std, Bash and GNU command-line tools. Run `bash verification/lean.sh` from the repository root. The verifier builds without a prior Lake cache, checks [the theorem inventory](../verification/theorems.txt), rejects an early-release claim and compares each step with an independently prepared trace.

For the C container, use GCC 13.3.0, Clang 18.1.3, compiler-rt, GNU binutils and the pinned [WP](../tools/verification/wp/README.md) and [CBMC](../tools/verification/cbmc/README.md) tools. Run `bash verification/c.sh` only after the generated rules and trace match [the ACSL reference](../verification/slot.acsl) and [the expected result](../tests/ledger/expected.txt). The C checks require a non-root user, writable batch directory and isolated temporary space.

The slot and range subset runs with `bash tools/verification/ci BATCH_ID`. Use a fresh identifier per attempt. It sends explicit inputs, checks the proof output against the C contract and compares file hashes again before and after the C build. A failed or incomplete command blocks the batch. Raw evidence stays in the controlled workspaces and local logs under `.local/verification/`.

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

## Byte range operations

[The layout protocol](m1-range.md) applies to offsets within a single parent pool. See the [API](../include/cf_range.h), [proofs](../proof/Range.lean) and [contract correspondence](../proof/RangeBridge.lean). The range checks run in a separate C workspace after the slot checks in the same CI command.

| C function | Returns | Lean correspondence and writes on success |
|---|---:|---|
| `cf_add` | 2 | `addRelation` checks remaining headroom, then writes one sum |
| `cf_mul` | 2 | `mulRelation` and `mulGuard` cover zero and the exact division bound, then write one product |
| `cf_align` | 2 | `alignRelation` rejects zero alignment. The only write occurs in `cf_add` |
| `cf_carve` | 3 | `carveRelation` checks both ends after `cf_align` writes a private temporary. One assignment commits the three spans |
| `cf_merge` | 2 | `mergeRelation` requires ordered adjacency. Two endpoint writes follow the final refusal, with no callbacks or observers between them |

All offsets, lengths and alignments are native unsigned 64-bit values. An output must be valid, initialized and exclusively owned through return. Each span occupies 16 B, with endpoints at offsets 0 and 8. A plan contains three spans at offsets 0, 16 and 32, totalling 48 B. No heap, retained reference or shared write is involved. The native layout has no wire representation. The caller retains responsibility for base-address alignment, common parent identity, ownership and whether spans can be reused.

`Range.clausesExact` covers the status, decision, refusal and success clauses. `Range.contractExact` relates those clauses to the optional result. The renderer's field names, guards, logic definitions and ACSL syntax require review. CI compares [its output](../proof/RangeRules.lean) with the [frozen annotations](../verification/range/range.acsl) and the source. The rejection witness for adding one to the largest representable value keeps 41 unchanged.

CBMC uses a single writer, two symbolic neighbors and unwind bound 2 with unwinding assertions. Addition and merging range over all 64-bit inputs. Multiplication, alignment and carving use [enumerated input families](../verification/range/bounded.sh) around small values, divisibility boundaries and overflow. The deductive checks use the full contract domain.

Batch `range-ci-02` on Linux AMD64 (input manifest SHA-256 `af929cd11eb7085996a18d55e470811c3b815641274cd00b38e19ae6b2dab896`) rebuilt 68 listed Lean theorems across slots and ranges. Both GCC and Clang in Debug and Release reproduced the slot trace and 72 range cases (42 accepted, 30 refused). The range checks proved all 60 [WP goals](../verification/range/wp-goals.txt), passed 112 bounded properties, reached 27 witnesses and caught seven [source mutations](../verification/range/mutations.sh). All four sanitizers ran each suite and identified their controls. The slot regression proved the same 73 WP goals as before.

WP initially timed out on a whole-struct merge. Assigning the same endpoints individually resolved the proof. The deliberately inconsistent addition frame timed out separately and was rejected by the exact annotation comparison. An earlier batch stopped after 12 TSan startup failures. The current cap is 48, restricted to the recorded pre-main collision. The passing run had 4 and 9 such failures on the slot tests and controls, and 17 and 2 on the range tests and controls. The runner retains all attempts and requires real execution for both.

## Lease transfer

The [lease protocol](m1-lease.md) models one frozen source version and one destination slot. A single ordered controller calls [`cf_lease_step`](../include/cf_lease.h) with locally validated evidence. The initial 24 B record starts with mode 0, boot 1 and an empty slot. Its six 32-bit words at offsets 0, 4, 8, 12, 16 and 20 represent mode, boot, phase, generation, operation sequence and payload length. A notice contains four 32-bit words passed by value. Both layouts are native. Only an authenticated replay starting at the initial state can justify restoration.

| Function | Returns | Correspondence and writes |
|---|---:|---|
| `transfer_code` | 14 | `codeExact`, `codeBound` and `unpack` identify a mode and a slot action. No writes |
| `lease_phase` | 7 | `phaseExact` maps modes to their local ledger phases. No writes |
| `cf_lease_step` | 6 | `commitExact`, `safeWords`, `outputExact` and `clausesExact` cover five refusals and one commit. Exclusive access lasts through the final store and return |

See the [proof bridge](../proof/LeaseBridge.lean) and [rendered contract](../verification/lease/lease.acsl). WP checks the C helpers against the generated logical definitions and verifies the public transition. Terminal generation cleanup consumes the current local evidence and never reopens lending. The controller is responsible for invalidating a receipt on repeated isolation, authenticating each event and enforcing deadlines. The C kernel cannot verify evidence provenance, transport completion or physical reclamation.

Use `bash tools/verification/unit-ci lease BATCH_ID` with fresh workspaces. The CBMC check uses one writer, sequential consistency, unwind bound 5 with assertions, two neighboring records for the one-step check and one record for recovery through up to 14 notices.

Linux AMD64 Docker batch `lease-ci-01` (input manifest SHA-256 `19bb9a10db56550a9877209c3bba2d05f11082882033aa7b22bd3129c3aa3c1d`) audited 79 Lean theorems including the shared ledger. GCC and Clang in Debug and Release matched all 35 traced notices and passed 33 additional boundary steps. WP proved all [191 registered obligations](../verification/lease/wp-goals.txt). CBMC passed 156 single-step and 158 recovery checks and reached 26 witnesses. Eleven [deliberate defects](../verification/lease/mutations.sh) produced their predicted first divergences. All four sanitizers ran and detected their controls. TSan encountered 16 and 22 pre-main collisions respectively. Two earlier frame goals timed out until the final default branch was expressed as two direct returns.

## Byte access and erasure

[The byte protocol](m1-bytes.md) uses an exclusive 4 B payload with four adjacent 8-bit fields and a separate 32-bit readback. The caller supplies the current 16 B slot metadata by value. The two initialized output objects must be valid and disjoint. No pointer escapes the call. In the test pool the two payloads account for 8 B, metadata for 32 B and two wipe receipts for 8 B. No part of the fixed 40 B control area is available for lending.

[`cf_access`](../src/cf_bytes.c) has six exits, no calls and nine direct store sites. The [bridge](../proof/BytesBridge.lean) checks the admission decision, all output values and the complete, disjoint behavior partition. Refusal preserves both objects. An accepted read writes only the readback. Each of the four write branches touches exactly one byte. Wiping touches all four bytes after draining, including any unused tail. The local receipt must precede release. The proof concerns observable C objects and makes no claim about copies in a driver, cache or persistent store.

Run `bash tools/verification/unit-ci bytes BATCH_ID`. Linux AMD64 batch `bytes-ci-03` (input manifest SHA-256 `01944d521504b0a3a7dd097875648437ae0969bc5c7290b4aea955ccb1a98b78`) audited 63 Lean theorems including the ledger. All four C builds matched 125 steps, 69 accepted and 56 refused. WP discharged [299 goals](../verification/bytes/wp-goals.txt). CBMC checked 96 properties, 30 witnesses and ten deliberate defects. Its single-call model uses three adjacent payloads and unrestricted 32-bit request values. The trace controller is test code.

All four sanitizers ran and detected their controls. One earlier batch exhausted the 48-start limit. The final run logged 19 TSan pre-main collisions on the trace and 18 on its control. The first two inventories each missed one goal because a failure diagnostic split a line of the captured transcript. The checked list came directly from the remote WP artifact, and the batch runner now flushes output before reporting a missing completion marker.

## Managed cells

[`cf_cell_step`](../include/cf_cell.h) binds the ledger, payload and wipe receipt in one 24 B object. Two adjacent cells hold 8 B of logical data and 40 B of control information. Their two 4 B payloads are physically separated. Start a new pool with zero-filled objects. The single owner supplies a separate initialized readback of `UINT32_MAX` per request. See the [cell protocol](m1-cell.md) and [correspondence proof](../proof/CellBridge.lean).

The controller has four return sites. An invalid control index, a missing release receipt or an unknown operation leaves everything unchanged. A delegated ledger action calls `cf_step` once and clears the receipt on success. A delegated byte action calls `cf_access` once and records a successful wipe. These are the only two direct store sites. The caller must keep the record private until return. The reachability and recovery theorems require truthful completion and reconciliation events.

Run `bash tools/verification/unit-ci cell BATCH_ID`. Linux AMD64 batch `cell-ci-01` (input manifest SHA-256 `97ca71e40afac591977459b405158f5066199b94a7e3164b8c96d4645346eb6a`) checked 83 Lean theorems including dependencies and all [74 WP goals](../verification/cell/wp-goals.txt) for this caller. It pinned the previously verified slot and byte implementations, headers and annotations. GCC and Clang in Debug and Release reproduced all 125 steps and a separate 17-step recovery check. Four sanitizer runs and controls passed, with 33 pre-main TSan collisions on the trace.

CBMC used one writer, sequential consistency and unwind bound 6. The two-cell single step passed 171 checks with 28 witnesses. The 22-call recovery path passed 172 checks with four witnesses. All five receipt mutations triggered their exact expected failures. This checks local state under exclusive access. No distributed operation or actual asynchronous device cleanup is certified here.

## Last use and cold data

[`cf_use`](../src/cf_use.c) makes a value-only decision. Its four exits reject mismatched evidence, isolate an unknown use, retain an authorized use before its deadline or end a confirmed use. It makes no calls and writes no memory. The [proof bridge](../proof/UseBridge.lean) covers the return codes and a separate audit of the bytes retained. The caller must apply a revoke or isolation to the same slot before leaving the exclusive window. A stale observation grants no rights. The [local evidence protocol](m1-use.md) assumes a trusted issuer, identity binding and monotonic time.

A test deliberately keeps a 4 B allocation live after its final consumer leaves. The ledger still balances at 8 B. The independent check finds a 4 B excess on the left. Correct retirement moves it to draining, keeps the authorized cold slot live and frees zero bytes until cleanup. Unknown live use is reported separately from the byte total. This is a scaled check. Issuer authentication and a full-sized 1 GiB workload are outside it.

Run `bash tools/verification/unit-ci use BATCH_ID`. Linux AMD64 batch `use-ci-03` (input manifest SHA-256 `e6c1165aaa2c0d3d70c7f54aca62fdf54ce7b1b1d0aa7e731b4e65240fcc2908`) verified 52 listed Lean theorems including dependencies. Four C builds matched 40 snapshots. WP proved all [18 goals](../verification/use/wp-goals.txt). CBMC passed 57 single-slot and 64 paired properties, reaching 30 witnesses in one serialized window with unwind bound 5. Four sanitizer tests and their controls ran, with 2 and 15 TSan startup conflicts respectively. Earlier fixture edits matched extra lines or no line. The final eleven one-line mutations were all caught at the expected first difference.

## Fragmentation and full-capacity reuse

The [fragmentation scenario](m1-fragment.md) exercises the existing range primitives on two independently aligned RAM allocations of 67,108,864 B and 32 B. The test checks every byte against the live tags or zero after each event. The first pool has 33,554,432 B free in four gaps. Its largest gap is 8,388,608 B, giving 75% external fragmentation. One contiguous 16 MiB request fails, two 8 MiB cuts succeed, and a subsequent drain permits a full 64 MiB loan. The small pool checks alignment, duplicate return and rollback when the second cut fails.

Run `bash tools/verification/scenario-ci fragment BATCH_ID`. In Linux AMD64 Docker batch `fragment-ci-01` (input manifest SHA-256 `07533a559a13a5eace2fe858dec190efdf7596a859eda0b16caecce74c15d4af`), 41 Lean theorems and both 39-step replays matched the independent reference. All four compiler configurations and four sanitizer runs with controls passed. TSan encountered 17 pre-main layout conflicts and its control encountered 15. WP and CBMC rechecked the existing range kernel with 60 proved goals, 112 bounded properties and 27 witnesses. These counts overlap the range results above. The test harness exercises two fixed scripts and makes no claim about general allocation policies, GPU memory or physical page residency.

## Complete core linkage

Batch `link-ci-01` compiled all six previously checked kernels together. The [ABI probe](../verification/link/c.sh) checks 10 C structures and 10 public signatures. GCC and Clang in both build modes produced AMD64 shared libraries with precisely the registered exports. An added entry failed the export check in all four builds. Clang also produced little-endian AArch64 freestanding objects in both modes, and the architecture check rejected an AMD64 object mixed into each set. These objects did not run. The [native ARM64 run](m1-arm64.md) subsequently tested eleven suites in Linux Docker.

Run the following from a reviewed working tree after checking the six kernels. Use a fresh batch name.

```bash
COREFLOCK_UNIT=link bash tools/verification/batch c BATCH_ID verification/link/c.sh \
  src/cf_{slot,range,lease,bytes,cell,use}.c include/cf_{slot,range,lease,bytes,cell,use}.h
```

## A continuous two-cell lifetime

The [53-step scenario](m1-lifetime.md) keeps the same two cells alive. The [Lean proof](../proof/Lifetime.lean) partitions the 48 B array into 40 B of metadata and two disjoint 4 B payloads. The [C replay](../tests/lifetime/replay.c) checks fields and offsets on the target ABI, counts available bytes from events and compares all data against an independent logical copy. It sends the outcome of `cf_use` to the same live `cf_cell_step` object in one serialized window.

In Linux AMD64 Docker batch `life-ci-01`, 90 listed Lean theorems passed, including dependencies. The four compiler builds and four separate sanitizer runs matched all 1,325 fields. New borrowers read zero at the old data and padding offsets, the neighboring cold byte remained 77, and the final balance was 8 B free with no outstanding use or wipe receipts. TSan logged four pre-main layout conflicts on the control. The test caught an unauthorized read at step 13, missed revocation at 20 and early return at 25. The fixed trace does not cover every guard in the synthetic policy adapter. The local authority table, time and evidence are test inputs. No external identity service or concurrent policy implementation is exercised.

Run `bash tools/verification/scenario-ci lifetime BATCH_ID`. The ordered input manifest for this run has SHA-256 `9f3ac5842b96c63b27c9f225f6945bc892f86442e82f9c60dac4537d027fcb90`.

### Verification integrity

The operator needs GNU `timeout` for the 90 s upload and 240 s execution transport limits. An expired connection cannot certify the remote job. Each new run needs its own identifier. A previous run of the use checks lost its completion record. Batch `use-ci-04` repeated both stages successfully.

The [gate supervisor](../verification/gates.sh) checks actual compiler outputs, status records, named proof goals, witnesses and mutation controls. Both a truncated child and a child emitting only a completion line were rejected. Each fault gets an independent output path. The two deliberate changes to rejection contracts must differ at the specified clause and contradict a concrete replay. A negative solver timeout remains inconclusive. All obligations for unchanged production contracts still require a valid result.

## Capacity under a tighter quota

The [capacity scenario](m1-capacity.md) represents the 4 GiB pool by 64-bit byte offsets. It checks both orders of two competing reservations, partial cancellation and a read-only view that must not be billed twice. A quota cut leaves 2,147,483,648 B of older work outstanding, including 1,073,741,824 B over the new cap. A later reservation fits exactly with 1 B still draining. Reclamation restores 3,623,878,656 B free alongside the 512 MiB holdback and the 128 MiB control reservation.

Run `bash tools/verification/scenario-ci capacity BATCH_ID`. Linux AMD64 Docker batch `m1-all-02-capacity` checked 40 Lean theorems and matched all 690 fields in the [46-row trace](../tests/capacity/expected.txt) across four compiler builds and four sanitizer runs. The controls were detected. TSan had nine startup conflicts on the trace and two on the control. The input manifest SHA-256 was `5ffc07fe1820b62b70651224ce6ecdd9b15fa0592feb82646576719ec7e7de6a`. WP and CBMC repeated the range checks. The test uses an ordered, two-entry stack with synthetic evidence. It exercises accounting without allocating a 4 GiB buffer or connecting two real clusters.

## Full-pool exchange

Run `bash tools/verification/scenario-ci swap BATCH_ID` with the two approved Docker workers. The [finite exchange model](m1-swap.md) uses six physical slots of 4 B each. The fixed replay compares 88 rows of 32 fields. A separate branch from each snapshot tests 17 operation numbers and four credential cases. The runner checks the Lean output digest before dispatching the C replay.

Linux AMD64 batch `swap-ci-02` passed 22 Lean theorems, 299 WP goals for the existing byte kernel and 96 CBMC properties for that kernel. Another 339 CBMC properties checked a single serialized C fixture transition with arbitrary event words and arbitrary pool fields except the two binary flags. The unwind limits were 7 for the six generations and byte loops and 69 for the 68-byte state comparison. All four compiler builds matched all 5,984 probes. Three mutations exposed early publication, late cancellation and stale credentials. The four sanitizer replays and controls passed. TSan retried seven trace and three control startup conflicts.

The input manifest SHA-256 was `0abff4741ce54a3374a12378f074a02ba9f191f1563481a99ef4f10c827c850a`. The exchange driver is a test fixture. Its single-step checks and finite comparisons do not establish unrestricted trace equivalence. Network delivery remains outside this fixture. See the [separate native ARM64 run](m1-arm64.md#extended-native-run).

## Segmented access

Run `bash tools/verification/scenario-ci views BATCH_ID`. The [segmented access fixture](m1-views.md) models a 16 B object, two simultaneous readers per block, one writer and 4 B of scratch space per endpoint. A write crossing the endpoint boundary can commit its first byte, encounter a reader on the second block and cancel the remainder. The test records the committed prefix and checks the physical directory, versions, reader IDs, scratch content and both 12 B balances after each event.

AMD64 Docker batch `views-ci-01` checked 13 new Lean theorems and 53 dependencies. The four compiler builds and four sanitizer runs matched all 2,464 fields. TSan retried one trace and nine control startup conflicts. Three mutations detected stale directory acceptance, incorrect candidate publication and duplicate release. The byte kernel passed 299 WP goals and 96 CBMC properties.

CBMC checked 634 properties on one serialized fixture step with arbitrary event fields, disjoint slots per side, binary availability and the window assumptions in [bounded.c](../verification/views/bounded.c). Loop limits were 7 and 141 for the general and comparison loops respectively. This check covers a single transition, with the complete fixed sequence tested separately. The input manifest SHA-256 was `6c56447c7baf47bb204b6653245d6b0e19b2843dbff790ad1e816fe142c65c70`.

## M2 offline preflight

The [budget model](m1-preflight.md) passed 21 declaration checks in Lean batch `preflight-04`. The negative control rejected dispatch with missing peer evidence. The proof source SHA-256 was `7bd898c693f72d78c4ac0b6d570c0ac854307ef7e5dda3c915b027a678973f30`.

The [worker limit check](../tools/verification/worker-limits) runs inside the site-specific engine adapter under its per-worker lock, with arguments `c limits` or `lean limits`. It requires the adapter's role, pinned image, job directory, free-space watchdog and cleanup functions. Use an approved adapter on each host. Keep site identities and private paths outside version control.

Batch `limits-02` used native Linux AMD64 Docker engines 29.10.2 and 29.1.3. Both temporary containers rejected 822,079,488 B and accepted 822,083,584 B as the minimum process lock limit. Both read back 1,073,741,824 B for the memory cap and Docker combined limit, zero cgroup swap allowance and zero current swap. Both kernels explicitly disabled zswap at build time. The containers had only loopback, no published ports, no host mounts and no effective capabilities. The samples cover startup only.

This checks limits before allocating any pages. The physical mapping, retention and authenticated two-host channel remain unverified. No worker can dispatch based on this result alone.

## Private route checks

The [four-worker report](mesh-connectivity.md) separates policy verification, first attempts, retries and teardown. The two TCP ports were reachable in all twelve directions after retries. The capacity experiments remain limited to A and B.

## M2 send admission

Run `bash tools/verification/worker-ci pace BATCH_ID` and `bash tools/verification/arm64 NEW_BATCH_ID pace`. The [outbound rule](m2-pace.md) uses eight bytes of state per direction. A permit covers one immediate write. Its rolling bound applies to admitted bytes. D06 still requires the actual network, stop and cleanup measurements.

Batch `pace-ci-01` rechecked 12 Lean declarations, the generated ACSL clauses and 22 decisions. All 54 WP goals passed for one function with four exits and four stores. CBMC checked 58 properties and reached six witnesses for one serialized call with arbitrary 32-bit words. All four native AMD64 builds and four independent sanitizer runs matched the trace. TSan retried 18 test and 17 control startup conflicts. The replay caught five mutations covering deadline, cancellation, chunk size, tick reuse and terminal state. The joint input manifest SHA-256 was `d9cb9fcbcee14da3a76a3d06d1ceb3cfdcd326bbda3cbcd1733b65d7c636904e`.

On native ARM64, `pace-arm-01` passed all four GCC and Clang debug and release configurations, ABI controls and 20 malformed-input checks. The input manifest SHA-256 was `6840a67bda0b69916d04f60aa83678a8582627c2e690598eba713f5346d28c3f`. The local runner checks 32 GiB by default. For an authorized temporary local run, `COREFLOCK_ARM_EPHEMERAL=1` selects a 4 GiB reserve with a 3,500 MiB container cap and equal combined limit. Build outputs live in tmpfs. The runner checks removal of the labelled container before returning success. Evidence and pinned tools are retained. Remote build limits are unchanged.

## M2 mapping decision

Run `bash tools/verification/worker-ci mapping BATCH_ID` and `bash tools/verification/arm64 NEW_BATCH_ID mapping`. The [mapping evidence check](m2-mapping.md) takes a 160 B read-only snapshot. The synthetic fixtures include a high aligned address, a wrapping interval, stale identity, one missing locked byte, a missing resident page and alternative backing.

Batch `mapping-ci-01` checked 14 Lean declarations and 34 fixtures. Frama-C proved 43 goals for one function with four returns and no direct writes. CBMC checked 212 properties for a single call on twenty arbitrary 64-bit words, with six reachability witnesses. The four AMD64 builds and all four sanitizer controls passed. TSan retried six test and one control startup conflicts. Five targeted mutations changed the expected decisions and were rejected. The joint manifest digest was `d22107e73b5d3bd4af7514cdcf466b5c4960af9adc61ea42c5862a2733619633`.

Native Docker batch `mapping-arm-01` passed all four ARM64 builds, including ABI and invalid-input controls. The input manifest digest was `a4d4f1dd5287f837af479b719109d425b7fa460114a3a67fe91a47b73502425a`. The decision checks the supplied observation. Production acceptance also requires live collection and evidence over the full holding period.

## M2 page writes

Run `bash tools/verification/worker-ci touch BATCH_ID` and `bash tools/verification/arm64 NEW_BATCH_ID touch`. The [page write pass](m2-touch.md) changes one byte per page. Its accepted domain reaches 200,704 pages. Two initial WP attempts timed out on pairs of page and offset variables. The Lean equivalence theorem justifies a single byte index for the preservation proof. All 26 WP goals passed, including loop termination, frame, bounds and both exits.

Batch `touch-ci-02` checked 14 Lean declarations, 12 reference rows, four native AMD64 builds and four sanitizer runs. TSan retried 36 trace and ten control startup conflicts. CBMC checked 22 properties, including an arbitrary byte and both adjacent guards, with six witnesses. Its accepted domain was bounded to three pages with unwind 5. Refusals ranged over arbitrary 32-bit words. In `touch-ci-01`, a deliberately faulty marker check admitted a full-size request in a three-page fixture and crashed. The final harness uses one in-bounds witness per mutation and requires normal execution with the wrong result for each. All five were detected. Every unmodified build retained the full trace.

The joint input digest was `292fbb63a52522a38a2139a3ec7b18c9671af644d88d47ad67383677b4d76566`. Native Docker batch `touch-arm-03` passed all four ARM64 builds and controls on manifest `44e04280a81b25314011df9972aacb16555efb942cfbc1dc50223a62e3c0890a`. Kernel residency is outside this result.

## M2 lock trial decisions

Run `bash tools/verification/worker-ci trial BATCH_ID` and `bash tools/verification/arm64 NEW_BATCH_ID trial`. The [cleanup order](m2-trial.md) defines actions following each success, failure and cancellation. The caller retains all errors.

Batch `trial-ci-01` rechecked 12 Lean declarations and 40 rows. WP proved ten goals for one function with four returns and no writes. CBMC checked nine properties with six witnesses against an independent table for arbitrary 32-bit inputs. All four native AMD64 builds, four sanitizer checks and five mutations passed. TSan retried one test and one control startup conflict. The joint manifest digest was `5dcd20299e0539c743bd54009a7414dbda074af416847ba956da75bbf3ea3de2`. Batch `trial-arm-01` passed four native ARM64 builds and controls on input manifest `0a78eeb4d547db42100df91dd3aa8339d3f961d5b94602c4a785bc14e05b9874`. A next-action result cannot attest to execution of a system call.

## M2 offline Linux measurements

[Guest trial](m2-guest.md) batch `guest-ci-01` rebuilt all 74 Lean declarations and checked the 12-row reference before building C. CBMC verified 20 properties with six witnesses for the actual seven-step episode driver, unwind 9, arbitrary failure mask and cancellation site, one owner and abstract syscall effects. Four native AMD64 builds passed. The identical GCC release executable ran on both workers, SHA-256 `9ef64ef3ba904e213e7f2f0a65829d472be74d4fedc9862da228ab885555ea72`. ARM64 batch `guest-arm-01` checked four native builds and invalid invocation on the local machine. Only the two AMD64 workers held test pages.

| Worker | Diagnostic peak B | Full peak B | Full cgroup current after process exit B | Locked per acquisition B |
| --- | ---: | ---: | ---: | ---: |
| A | 25,923,584 | 827,232,256 | 4,276,224 | 822,083,584 |
| B | 23,429,120 | 826,843,136 | 4,034,560 | 822,083,584 |

The two diagnostic acquisitions per worker each covered 16,777,216 B. A real one-page short lock split the interval and yielded 16,773,120 locked bytes. A protection change produced three mappings. Both controls were refused. Other negative cases used injected statuses, evidence or policy fields. After the diagnostic on both machines, each ran two full local acquisitions and releases. Each full sample had a single mapping with size, RSS, anonymous and locked lengths equal to 822,083,584 B. Both workers reported zero swap, no max or OOM events, zero process locks and no overlapping range after release. The cgroup also included a supervisor and executable while final counters were read. All four containers were removed. An earlier diagnostic had no removal acknowledgement on B. The next run required an empty temporary engine and waited for confirmed removal.

Reproduce with `COREFLOCK_GUEST_TRANSPORT=/path/to/approved-adapter bash tools/verification/guest-ci NEW_BATCH` on the dispatch Mac. The adapter accepts a build role and size, acquires the local engine and storage lock, sources the same watchdog and cleanup environment as the [limits check](../tools/verification/worker-limits), then consumes the verified runner input. Keep that adapter private. Before use, review the worker policy, thread of execution, site authority and rollback. The run requires 5 GiB free on the host and 3 GiB in the guest at entry, a 60-second container lifetime and a 40-second measurement timeout. The full release trace digest was `52e97bdae8e6c0c4010f255bd8bb6572b4eedbcda0df92f43b31c97b07b6d495` on both workers.

The Linux system calls and procfs parser are experimental measurement code. The symbolic episode proof models their outcomes. They have no standalone WP or sanitizer certification. The offline observations use separate site build images. They cannot establish continuous physical retention on Windows, concurrent two-host ownership, network delivery or the 1.5 GiB object.

### Dual-channel admission

See the [private transport preflight](m2-transport-preflight.md) for the separate container and network measurements.

The [pair decision](m2-pair.md) consumes a 120-byte snapshot by value. It checks both lanes against the same local authority and rejects a shared connection reference. Pointer-based attempts timed out during WP. The revised contract was generated on B before changing the C signature. Passing by value removes pointer validity assumptions inside this function. The caller must still build a complete, synchronized snapshot. The ABI size does not measure total stack traffic.

Run `bash tools/verification/worker-ci pair NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH pair`. In pair-ci-01 B audited 13 Lean declarations and replayed 48 rows. A discharged 107 split WP goals, passed four CBMC properties with six coverage witnesses, and caught five source mutations. All four sanitizer controls fired. GCC and Clang debug and release replay passed on AMD64 and native ARM64 (pair-arm-05). The respective B, A and ARM input manifest digests were `fc0edd324727158f999f006f6b7eed0e677773f0cc349c552e0009defa22099c`, `69670f3d0e076734f44b61df1d64da9445e237b7b3931d0d7806f982d6afdd41` and `70219b171afc6e03af86d053ec16721a05687130276df2799bdb7c0df6d57ff0`. Actual transport authentication, revocation and live delivery require separate evidence.

### Session records

Run `bash tools/verification/worker-ci hello NEW_BATCH` followed by `bash tools/verification/arm64 NEW_ARM_BATCH hello`. The [session check](m2-hello.md) accepts an 88-byte value consisting of local expectations and a decoded 48-byte record. It has one function, two exits and no state writes. The caller owns decoding and phase transitions.

Batch hello-ci-01 matched 40 fixtures, audited 10 Lean declarations, proved 86 WP obligations and passed four CBMC properties with six witnesses. Five mutants were detected. Both native architectures passed GCC and Clang debug and release replay. All sanitizer controls fired on AMD64 after two pre-main TSan layout conflicts for the replay and seven for its control. The combined input digest was `0c6053a8b21ba881317b450110da43e4b0948c892b426ec6d26e53324d7ba58c`. The native hello-arm-01 input digest was `d54052b00d61e8d508288e994aebc754124536bdc363cc9ca2ee861864f2cd28`.

### Network word conversion

The [octet codec](m2-octets.md) has two functions, two returns and no stores through pointers. Reproduce with `bash tools/verification/worker-ci octets NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH octets`. Batch octets-ci-05 audited eight declarations, proved seven WP goals and passed 14 CBMC properties with six witnesses. Both native architectures passed four replay builds and all five AMD64 mutations changed their designated output. All four sanitizers detected their controls. TSan encountered 19 pre-main layout conflicts on the replay and two on its [negative control](m2-race.md). The combined input digest was `3374cb295557df1d78d9b228af86545e2d77436bfcd048392be6c79504229360`. The octets-arm-03 input digest was `a77977041124092539ab6c52d64f404e084c478496f865fbbe333b92add09b49`.

### Session composition

Run `bash tools/verification/session-ci NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH session`. The [two-lane integration fixture](m2-session.md) exercises the existing pair, record and codec kernels. B audited 44 declarations. A checked both endpoints symbolically for one pair of records generated from arbitrary local words. All 15 CBMC properties passed, with six witnesses. Twelve decisions and four entire 48-byte records matched Lean on both architectures with GCC and Clang in debug and release builds. The four AMD64 sanitizer controls fired after two pre-main TSan layout conflicts for replay and three for the control.

The session-ci-01 input digest was `3b6f2f092488a05a92f2dd3960c675b4a2afdf948267c9210950ca3bcaa6073c`. The session-arm-01 input digest was `bdb8acb1975bb2b76040b9ab6077a1f34ad42d69bbbd0a520bd50223e279fdd5`. The test adapter in tests/session/binding.h is covered by the composed CBMC run. Its helpers have no separate WP contracts. This fixture uses complete records and synthetic local observations. Live sockets and partial transport operations remain outside the test.

### Bounded handshake probe

See [live record checks](m2-live-binding.md) for two-lane transport receipts and the incomplete first attempt at a truncation test.

Run `bash tools/verification/record-ci NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH record`. The [probe](m2-record.md) emits or verifies a single bounded record. The record-ci-01 and record-arm-01 batches matched 54 observations, audited 52 Lean declarations and passed 21 CBMC properties with six witnesses. The symbolic check covers arbitrary record contents, length, stream status and expected fields for the diagnostic roles. The command parser and stdio are test adapters, checked dynamically on both architectures. The AMD64 controls passed with three TSan control startup conflicts. The input digests were `4c8adbaf94ae1a5e5343b3ddf285c7877b261e35bd29e3f446dfd09aeddc90d5` and `c5cbbabdaf008ac6b786cc29394e76b320c5b33bbaa76dcbf3a172b96405360e`. The AMD64 GCC release executable had SHA-256 `fa85fd35c9123f5511dda8b53cf986b4877e8ee1662e2517ba5ed58e53169955`.

### Contiguous payload spans

Run `bash tools/verification/worker-ci chunk NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH chunk`. The [span decision](m2-chunk.md) reads a 96-byte value. It has one function, two exits and no state writes. Batch chunk-ci-01 audited 12 Lean declarations and proved 80 WP goals. Eight CBMC properties checked the 32-bit endpoint against 64-bit arithmetic and a second call with the advanced cursor. Six witnesses and 40 replay rows passed. Mutations bypassing cancellation, block identity, operation identity, offset continuity or tail bounds were detected. All sanitizer controls fired after ten pre-main TSan layout conflicts on the replay. Both architectures passed GCC and Clang debug and release. Input digests were `a39cfa4fda52a396c24c6259e40b0cc6633c0b9320d9ba30810f9a2de78143bd` and `c998b00bd4b7f41c013dd5e95fffb4a49e75120a60f48559aad39d8121f6dec5` (chunk-arm-01).

### Receipt decision

Run `bash tools/verification/worker-ci receipt NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH receipt`. The [completion check](m2-receipt.md) uses a 40-byte value, one function and three exits. It writes no state. Batch receipt-ci-01 audited ten declarations and verified 64 WP obligations, seven CBMC properties and six witnesses. Both native architectures replayed 32 cases in debug and release with GCC and Clang. Five mutations were caught. All four sanitizer controls fired after one pre-main TSan layout conflict for the replay and seven for the control. The combined and receipt-arm-01 input digests were `c2e366eeab7df644d5b52952704f1a5562118a3a6ce070a2c8d1c68c30f08dd1` and `ea651fa0eb3ad6b02fa113914e614d9cae37407ed66ba571d7a455d213306719`. The decision relies on independent evidence of source and recipient integrity.

## Resident worker lifecycle

The [service decision](../worker/cf_service.c) checks a [32-byte snapshot](m2-service.md) on each transition. Only a settled request can return to idle after receiving data. Cancellation, lost authority and invalid order stop the session. The caller supplies the local evidence and handles I/O and recovery.

Run `bash tools/verification/worker-ci service NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH service`. The service-ci-03 and service-arm-03 batches checked seven Lean declarations, 20 trace rows, 48 WP obligations, eight CBMC properties with six witnesses, five mutations and the separate sanitizer controls. The static library includes this decision.

## Resident C process

Build the [Linux event loop](../worker/resident.c) against the archive above with `gcc-13 -std=c17 -Ibuild-c17/include worker/resident.c build-c17/libcoreflock.a -o build-c17/coreflock-worker`. It needs a [local supervisor and private pipes](m2-resident.md). The [process test](../tests/resident/process.c) shows how to launch and interrupt it.

Run `bash tools/verification/resident-ci NEW_BATCH` and `bash tools/verification/arm64 NEW_ARM_BATCH resident`. In resident-ci-02 and resident-arm-01 each compiler and mode ran four child processes. Each child processed 100 simulated request cycles and then lost one input or guard during a partial record. The test required output closure within one second. These are local pipe timings.

Lean audited 14 declarations. CBMC checked 17 properties and six witnesses for the completion decoder and transition. Four mutants bypassing a ticket or guard were rejected. The POSIX adapter was tested dynamically with separate address, undefined behavior, leak and thread checks. The adapter relies on OS pipe and clock semantics. These runs do not establish cross-host transfer.

## Two-host diagnostics

The [C stream diagnostic](../tests/duplex/peer.c) checks paired handshakes and exchanges 200 numbered requests on existing mutually authenticated connections. The [live measurements](m2-duplex.md) include the failed attempts and the raw round trips before and after rebuilding both endpoints.

In [runs 17 and 18](m2-duplex.md#resident-binding-test) the diagnostic supervisor started the resident C event loop. Both peers reported idle on a fresh binding. With stale records the listener withheld both acknowledgments and the initiator timed out. No RAM was granted.

The [response deadline test](m2-duplex.md#response-deadline) repeated the stale binding with an internal three-second limit. Both C processes rejected the exchange before the outer timeout. A fresh pair then completed another 200 requests.

The [single-object diagnostic](m2-duplex.md#single-object-exercise) exercised 8 KiB, 64 KiB, 256 KiB and 2 MiB in both directions. The [128 paired measurements](m2-object-23.csv) cover delivery and verification of synthetic objects in private staging memory. Distributed storage and sustained-load acceptance remain pending.
