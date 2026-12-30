# RAM trial time budget

The owner supplies N (384 or 1536), the slowest completed 32-object one-way round, the slowest completed 32-pair exchange, local overhead including cleanup, and remaining authorized time. All durations are positive whole milliseconds rounded up. All inputs are unsigned 32-bit integers. Reject incomplete or stale calibration before calling this function. Never subtract control RTT or divide by the faster endpoint's time.

The result is the required total deadline in milliseconds or zero for refusal. Initial fill takes N/32 one-way rounds. Two sweeps take 2N/32 exchange rounds. Triple the sum including local costs, then require it to fit the remaining authorization. A numeric fit alone grants no resources.

Run 51 ended after both endpoints reported 85 of 96 pairs. Endpoint B hit the 360-second process alarm, A exited with status 1. Both temporary workers and forwards were removed. No measurements from this incomplete run may establish a baseline. The older 130079 ms exchange and the 99586 ms fill are separate historical inputs for a refusal test only. They do not establish a fresh calibration.

## Direct path measurements 54 and 55

[Exchange 54](m2-duplex.md#swap-recalibration-54) measured 149,676 ms for the slowest 32-pair interval. The [A to B fill diagnostic](m2-flow-55.csv) then delivered all 96 objects. All eight paired observations during fill were direct. Each round sent 67,305,472 application data bytes and returned 512 acknowledgement bytes. Both workers returned zero and were removed along with the temporary forwards.

| Round | A elapsed ms | B elapsed ms |
| --- | ---: | ---: |
| 0 | 35980 | 35967 |
| 1 | 131811 | 131824 |
| 2 | 114217 | 114868 |

The container peaks of 18,092,032 bytes on A and 18,800,640 bytes on B were already present at the first observation. These are upper bounds for the diagnostic, with no incremental peak attributable to the transfer.

At 384 stable slots per site the transfer terms alone require 36 × 131,824 + 72 × 149,676 = 15,522,336 ms after the margin. Within 18,000,000 ms this leaves at most 825,888 ms of unmultiplied local cost, including setup and cleanup, if no time has elapsed. Reduce this allowance as the authorization clock advances. The diagnostic payloads are synthetic and the effective path must be checked again before launch. This calculation does not authorize a formal run.

### Locked calibration 75

The [paired measurements](m2-locked-75.csv) supersede the earlier diagnostic for this admission decision. The slowest 32 fills took 139,719 ms on A and the slowest 32 exchanges took 217,004 ms on B. The transfer terms alone consume 20,654,172 ms with the required margin. The five-hour ceiling is short by 2,654,172 ms before setup, cleanup and elapsed time.

For any future M2 calibration, if fill time plus twice exchange time reaches 500,000 ms, no positive local allowance can fit within five hours. The replay checks that boundary, the measured rejection and the mathematical minimum with a hypothetical 1 ms local allowance. Events with longer windows exercise arithmetic only.
