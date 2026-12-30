# M2 outbound budget and revocation

Each worker has a separate outbound budget for one attempt. A single writer owns both lane clocks. Start the clock before setup. Sample elapsed whole milliseconds from a monotonic clock. The caller must stop on a failed or regressing clock, loss of authority, or a cancellation request. Set stop to a nonzero value for any such event. Never reset state on a reconnect. A new attempt requires new authority.

An input row contains control-ready, data-ready, elapsed, lane, bytes and stop, all unsigned 32-bit words. Initial ready times are zero. The output has result, new control-ready and new data-ready. The decision order is as follows.

1. A stop, an elapsed time of at least 7,200,000 ms, or either ready time beyond 7,200,000 permanently closes both lanes at 7,200,001. Return 2. The independent external deadline must include cleanup.
2. Reserve at most one positive chunk per lane per millisecond. Control (0) allows up to 1,024 B and data (1) up to 16,384 B. If ready, set just this lane to elapsed + 1 and return 1. Permit a single immediate nonblocking send up to that length. Discard unused credit even after a failed send. All subsequent bytes, including retries, require another reservation.
3. Otherwise return 0 without writing. No deferred permits or accumulated idle credits.

V01 bounds the combined charge over any rolling second. With floor sampling, a second can intersect 1,001 millisecond bins. At most 17,425,408 B can be admitted, below 20,971,520 B. V02 requires a single writer and two disjoint words. V03 and V08 give cancellation priority. V05 and V06 require the caller to retain terminal state, freeze unfinished work and enforce a separate cleanup timer. V10 bounds each chunk. V04, V07 and V09 belong to the data and ownership models. This decision models admissions. Measure the actual transport separately, including framing and retransmission.

The verification boundary includes the printer for the four ACSL behavior clauses, C type layout, clock sampling and execution of the returned permits. Raw wall time, packet scheduling and network-stack overhead cannot be proved by the decision alone.
