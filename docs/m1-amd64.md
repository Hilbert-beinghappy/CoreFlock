# Linux AMD64 local core checks

Batch `m1-all-02` checked 239 distinct Lean theorems across the six modules and three fixed scenarios.
Input manifest SHA-256 was `c3982735059a16f853f11366c09412902c9e8fc29652729d527f19036c20c867`.

| Unit | Functions | Returns | Direct stores | Postconditions | Bridge theorems | WP valid | CBMC passed | Witnesses | Mutations caught |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| slot | 3 | 23 | 1 | 7 | 5 | 73 | 105 | 23 | 4 |
| range | 5 | 11 | 5 | 20 | 8 | 60 | 112 | 27 | 7 |
| lease | 3 | 27 | 6 | 7 | 19 | 191 | 314 | 26 | 11 |
| bytes | 1 | 6 | 9 | 7 | 10 | 299 | 96 | 30 | 10 |
| cell | 1 | 4 | 2 | 12 | 15 | 74 | 343 | 32 | 5 |
| use | 1 | 4 | 0 | 5 | 6 | 18 | 121 | 30 | 11 |
| Total | 14 | 75 | 23 | 58 | 63 | 715 | 1091 | 168 | 48 |

The table counts the registered checks once per module. Store sites are assignments under exclusive access. Publication occurs at the successful API return. Bridge theorems include supporting lemmas. Bounded properties are counted per harness. Scenarios reuse existing kernels and add no product entry points.

Native ARM64 execution, concurrent clients, external authorization and physical backend acceptance remain open. See [the verification details](README.md) for scope and assumptions.

## Trace and control results

The 9 replays covered 578 steps per build, including the byte trace repeated through the cell controller. All 36 compiler runs and 36 sanitizer runs with separate controls completed. TSan recorded 44 startup conflicts on replays and 55 on controls before successful execution.

The two deliberately false refusal contracts were exercised 4 times, including range repetitions. The negative solver result was inconclusive 4 times. Each change was detected by the contract comparison and a concrete execution witness.
