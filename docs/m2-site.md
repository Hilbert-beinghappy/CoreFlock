# Physical placement check

Before counting two workers, resolve each authenticated observation against the current owner-approved registry. Use a single trusted registry namespace for both endpoints. Assign nonzero, collision-free 32-bit references to physical hosts, resource roots, engines and worker instances. Never derive independent IDs from remote contexts, addresses or image names. The epoch changes on engine or worker replacement. Refuse missing or ambiguous evidence and exhaustion of the registry. Read both observations in one stable interval.

The check consumes two 48-byte records by value. Each record carries the expected host, root, engine, instance and epoch, the five corresponding observations, a current-connection flag and an owner-verification flag. Return one only if the snapshots match, both flags are exactly one and all four identities differ across workers. Epoch numbers may coincide on different hosts. Return zero otherwise. No mutation, I/O, capacity arithmetic or allocation occurs. Policy, lease and resource checks remain independent. The caller must invalidate the decision on disconnect or any registry change.

## Verification

Run `bash tools/verification/worker-ci site NEW_BATCH` with the configured private adapters. Batch `site-ci-01` checked nine Lean declarations, the generated contract, a rejected same-host counterexample and 41 reference rows. The C inventory contains one function with two returns, no stores and no calls. Frama-C WP proved 89 obligations covering the two exhaustive and disjoint behaviors and the empty write set. CBMC checked seven properties and six witnesses over arbitrary 32-bit fields with a bound of five. The test also reverses the two inputs to check symmetry. Five mutations removed the host, root, engine, epoch and owner checks individually. All five were detected.

Both Linux AMD64 compilers passed debug, release, invalid ABI and replay checks. The address, undefined behavior, leak and thread sanitizer controls passed after 15 TSan startup conflicts. Library batch `lib-ci-04` exported 22 functions and linked 24 replay suites in each of the four configurations. These results cover the predicate on supplied snapshots. The collector and the registry that issue those snapshots require separate verification.

## Offline worker observations

Run 44 compared the two owner-designated hosts without enabling any network in the containers. Compare the platform UUID and engine ID using a fresh per-run salt at the observation endpoints. Keep machine identifiers and digests out of the public record. Both hosts returned different platform references and different engine references. Each host ran two distinct worker instances concurrently on its own engine. Selecting the socket through the environment and through the Docker CLI host flag returned the same engine and primary instance on that host. An explicitly missing private socket failed on each host.

The dispatcher assigned one resource root per physical host and mapped the four distinct instances to fresh integers. The epoch was a run reference. For the missing-socket observations the dispatcher cleared the live flag on an otherwise matching snapshot. Both workers ran the same library-linked replay executable with SHA-256 `bab69b5bde46df913b42ba53268fc52aef0d7d24d2f857678f9358971a4cee01`.

| Ordered observations | Decision on A | Decision on B |
| --- | ---: | ---: |
| A primary, B primary | 1 | 1 |
| B primary, A primary | 1 | 1 |
| A primary, second A container | 0 | 0 |
| B primary, second B container | 0 | 0 |
| A primary via both selectors | 0 | 0 |
| B primary via both selectors | 0 | 0 |
| A primary, missing B engine | 0 | 0 |
| Missing A engine, B primary | 0 | 0 |

These are replayed observations under a single dispatcher. A registry service still needs to authenticate the binding, persist the epoch across restarts and invalidate a snapshot before a later allocation. Run 44 used no remote Docker API. Both secondary containers were removed before replay and both primary containers after replay.
