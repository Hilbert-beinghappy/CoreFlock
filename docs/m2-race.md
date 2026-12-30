# TSan negative control

The original single-write control returned zero during octets-ci-02. A barrier experiment also missed the race. Both failures remain invalid runs. The cause of those misses has not been isolated. The replacement is a test-only, deliberately racy executable. Never link it into a worker.

Both threads traverse the same 64 integers in opposite orders. A relaxed atomic flag delays the parent until the child has written, without providing release/acquire synchronization. The model in Race.lean projects the successful create and join path to one location at a time. It assumes the specified pthread and relaxed atomic semantics. It proves six properties of this graph and index mapping. The control intentionally violates C data race freedom. A positive sanitizer report is required.

Run the following from the approved dispatch environment with unique batch names.

```bash
COREFLOCK_UNIT=race bash tools/verification/batch lean NEW_B verification/race/{lean.sh,theorems.txt} proof/{lean-toolchain,lakefile.toml,Race.lean}
COREFLOCK_UNIT=race bash tools/verification/batch c NEW_A verification/race/c.sh verification/race/control.c
```

B audited race-03. On A, race-c04 and race-c05 exhausted the 48-start layout limit on one sample each. In race-c06 both instrumented writes were present and all 12 samples reported a race and exited 84. The runner retained 94 pre-main layout failures separately. A clean exit or missing race report fails immediately. The independent control run does not certify a worker build.

The ARM baseline gate caught the initial edit to the frozen M1 detector. Its original digest was restored. The M2 control now lives in verification/race/control.c. The independent race-c07 run on this file confirmed both instrumented writes and 12 of 12 detections after 108 pre-main layout failures across the run.
