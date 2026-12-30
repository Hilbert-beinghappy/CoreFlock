# Transfer cutoff

The owner chooses an immutable profile before starting either worker. Profile 0 is an ordinary two-hour attempt. Profile 1 is restricted to a formal two-host M2 trial with a fresh complete calibration, and has a six-hour upper bound (21,600,000 ms). No client may set either the profile or calibration evidence. Other profiles fail closed. The maximum is not a lease renewal or a reason to change a running attempt.

Supply profile, calibration evidence (0 or 1), actual approved deadline, elapsed time, reserved cleanup time, and stop flag. All durations are whole milliseconds relative to the same monotonic start before setup. Use the smaller of the granted time and the planned deadline. Reject missing cleanup time, expired authority and every nonzero stop signal. Return only the time available before cleanup must begin. The caller must latch a zero result, reject regressing clocks and retain the original start across all reconnects. This function does not renew authority or grant a send permit.

The existing two-hour pacing API and 360-second calibration alarm remain unchanged. Both incomplete exchange attempts (51 and 52) exhausted the alarm after 85 and 73 of 96 pairs respectively. Neither qualifies as a fresh complete calibration.
