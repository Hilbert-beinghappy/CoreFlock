# RAM trial time budget

The owner supplies N (384 or 1536), the slowest completed 32-object one-way round, the slowest completed 32-pair exchange, local overhead including cleanup, and remaining authorized time. All durations are positive whole milliseconds rounded up. All inputs are unsigned 32-bit integers. Reject incomplete or stale calibration before calling this function. Never subtract control RTT or divide by the faster endpoint's time.

The result is the required total deadline in milliseconds or zero for refusal. Initial fill takes N/32 one-way rounds. Two sweeps take 2N/32 exchange rounds. Triple the sum including local costs, then require it to fit the remaining authorization. A numeric fit alone grants no resources.

Run 51 ended after both endpoints reported 85 of 96 pairs. Endpoint B hit the 360-second process alarm, A exited with status 1. Both temporary workers and forwards were removed. No measurements from this incomplete run may establish a baseline. The older 130079 ms exchange and the 99586 ms fill are separate historical inputs for a refusal test only. They do not establish a fresh calibration.
