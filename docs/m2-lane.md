# Formal M2 lane reservation

Use only for an owner-authorized formal two-host M2 run with fresh calibration and a maximum duration of six hours including cleanup. Ordinary diagnostics and calibration keep their existing two-hour pacing API. A trusted supervisor owns both lanes and a single monotonic clock. It supplies current calibration evidence, immutable authorized end, elapsed time, cleanup reserve, stop flag, lane-ready time, lane ID and byte request. Times are whole milliseconds since setup began. Never accept these fields from a client.

UINT32_MAX closes the attempt on either lane. A zero result refuses this request and leaves the ready time unchanged. On any other result, update the selected ready time to that value before one immediate nonblocking send. A failed or short write forfeits unused credit. Always charge retransmissions. Serialize reservations, latch cancellation across both lanes, and signal stop on a failed or regressing clock. Never reset on reconnection.

Control admits at most 1024 bytes per tick and data admits 16384. A rolling second intersects at most 1001 bins. The combined application ceiling is 17,425,408 bytes. Transport overhead needs independent accounting.
