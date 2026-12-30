# Offline page-lock trial order

This finite procedure tests local Linux guest mappings on a single authorized worker. One container, one process and a single owner hold the entire range. The caller checks limits, the stop signal and the deadline before starting. It never publishes a slot. An external deadline covers cleanup. Use only non-sensitive synthetic markers.

| Completed action | Ordinary successor | Failure | Success with cancellation |
| --- | --- | --- | --- |
| 1 Map one anonymous range | 2 | 0 | 7 |
| 2 Set mapping protections | 3 | 7 | 7 |
| 3 Touch each page | 4 | 7 | 7 |
| 4 Lock the complete range | 5 | 7 | 6 |
| 5 Collect evidence | 6 | 6 | 6 |
| 6 Unlock | 7 | 7 | 7 |
| 7 Unmap | 0 | 0 | 0 |

Each input row has the just-completed action, failure word and stop word. Nonzero flags assert failure and cancellation respectively. Output is the next action. Zero ends the procedure and never denotes successful evidence on its own. Invalid actions select zero and require quarantine. The driver records every action and result, including the first failure and each cleanup outcome. A refused lock can leave some pages locked. Unmap the entire interval even in this case. A failed unmap blocks reuse until independent teardown evidence. A cancellation during cleanup cannot suppress either pending release action.

The executable model selects one of four disjoint cases for a single decision. The seven-action path has no retries and no external callback inside this decision. A stop before the first action prevents the driver from starting. V02 and V03 assume one owner and generation. V05, V06 and V08 require cleanup and no further work on failure or cancellation. V01, V04, V07, V09 and V10 need the independent budget, mapping, identity and time checks. The adapter owns syscall outcomes, sample accuracy, signal delivery, elapsed time and actual resource release. The decision cannot certify those effects.
