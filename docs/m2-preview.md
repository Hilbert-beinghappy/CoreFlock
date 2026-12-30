# Admission preview

Send one canonical ASCII object per LF-terminated line, with no extra whitespace, repeated fields or escapes. The frame limit is 128 bytes excluding LF. Both fields are positive decimal strings of at most 20 digits. For example:

```json
{"v":1,"op":"preview","request":"9007199254740993","bytes":"4096"}
```

The owner supplies one fresh native admission snapshot per line over a separate trusted descriptor. Never let the submitter supply that descriptor. A local wrapper must enforce session expiry, authenticate the actor, obtain the current ledger and bound the process lifetime. The CLI replaces the requested charge and checks the snapshot. A preview neither creates a job nor reserves space. A denial must not disclose capacity to an unauthorized caller.

Build from the repository root on Linux after building the [archive](README.md).

```sh
gcc-13 -std=c17 -Iworker cli/preview.c build-c17/libcoreflock.a -o build-c17/preview
```

Invoke with no arguments. Descriptor 3 carries one 160-byte native `struct cf_admission` per complete line, including malformed lines. The timestamp is the owner's snapshot time in milliseconds. The supervisor must bind each snapshot to the corresponding request and must never queue stale approvals. A missing or short snapshot or an unterminated final line exits with status 2. An invalid frame consumes one snapshot and returns a format denial with both numeric fields set to zero. The next line starts a fresh frame.

Lean models the decision, numeric decoding and reference replies. CBMC checks the C decision and cursor bounds. The Linux I/O loop and literal matching are tested against the reference trace and binary edge cases. This executable provides no execution or authentication service.
