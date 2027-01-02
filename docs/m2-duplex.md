# Paired stream exercise

One foreground C process owns two already authenticated private streams for the duration of a diagnostic. The TLS wrapper must bind each stream to the intended role and lane, enforce revocation, and terminate the process on identity or policy loss. The worker accepts no external TCP connections. Its local inputs are a role and a fresh generation. Diagnostic job 11, attempt 3, boot references 4 and 5 and policy 7 are reserved for synthetic traffic.

A sends two HELLO records. B checks both before either ACK. A checks both replies. Each direction then initiates 100 short exchanges, A first. One exchange uses two requests and two replies, one each per lane. Each 16-byte record carries generation, exchange number (1 through 200), sender and lane in big-endian order. A stale, swapped or interrupted lane terminates the run. No application data or resource grants are permitted. V02, V03 and V08 require a live authenticated pair. V01 and V10 require exact lengths and matching sequence. V06 and V09 leave cleanup with the supervisor. A timeout or failure on either side invalidates the joint result.

## Reproduction

Use `bash tools/verification/duplex-ci NEW_BATCH` for the AMD64 checks and `bash tools/verification/arm64 NEW_ARM_BATCH duplex` for native ARM64. With no arguments the executable runs paired Unix socket tests including a stale generation. With arguments `A GENERATION` or `B GENERATION`, give it control read/write descriptors 3 and 4 and data read/write descriptors 5 and 6. Keep each duplex pair on a distinct mutually authenticated TLS 1.3 session. The program prints one sequence number and one local elapsed time in nanoseconds per initiated request. Require both exits to be zero and check all sequence numbers. The alarm bounds the entire exchange at 45 seconds.

The duplex-ci-01 and duplex-arm-01 builds matched 404 observations across both compilers and optimization modes. Lean audited 59 declarations. CBMC checked 32 properties and six witnesses for the 16-byte records. The AMD64 sanitizer controls passed after 19 pre-main TSan layout conflicts. Stream delivery, OS timing and TLS behavior are outside the symbolic packet check.

## Live attempts

The AMD64 release digest was `c52bf18ed41a45a3911132d517e20372e102578b14e3a89eceaf390f936530ba`. Runs 11 and 12 completed mutual certificate verification but both applications exited with status 1. Run 12 recorded zero application bytes in all four streams at each endpoint. Run 13 stopped during launcher preparation before opening the private listener.

Run 14 reproduced the empty streams after copying the coprocess descriptors to 11 through 14. An isolated reproduction showed that the shell could use the pipes but the executable did not inherit descriptors 3 through 6. Opening the same four pipe ends as files in the launching shell delivered 48 bytes per outgoing lane. With descriptors 11 and 13 for reading and 12 and 14 for writing, the tested Linux redirection is as follows.

```sh
"$peer" "$role" "$generation" 3</proc/self/fd/11 4>/proc/self/fd/12 5</proc/self/fd/13 6>/proc/self/fd/14
```

## Paired round trips

Run 15 used binding 60015. Both containers and private forwards were removed before run 16, which used new certificates and binding 60016. Both runs used the [private transport setup](m2-transport-preflight.md). The peer status sample on B reported a direct path in each run. The samples do not exclude path changes between observations. The shell warned about the concurrent control coprocess when starting the data coprocess. Both channels completed and both endpoints exited successfully in each run.

Each lane carried 3,248 application bytes per direction, comprising 48 handshake bytes and 200 records of 16 bytes. All eight stream digests matched the opposite receiver and an independent encoding of the expected sequence. Neither run had a missing or failed exchange. The nearest-rank measurements below span sending both requests through checking both replies. The raw CSV files retain both initiators in sequence order.

| Run | Initiator | p50 ns | p95 ns | Maximum ns |
| --- | --- | ---: | ---: | ---: |
| [15](m2-duplex-15.csv) | A | 6351054 | 8319234 | 47262267 |
| [15](m2-duplex-15.csv) | B | 6381838 | 8117981 | 9867931 |
| [16](m2-duplex-16.csv) | A | 5808813 | 7942938 | 19621227 |
| [16](m2-duplex-16.csv) | B | 5799137 | 7807888 | 15618678 |

Both TCP connections originated on A. Each side initiated application exchanges. These measurements exclude connection setup and authentication. They do not measure in-process reconnect time or recovery of outstanding work. The diagnostic has no live allocation authority and runs separately from the resident event loop.

## Resident binding test

After validating both handshake records and completing exchange 1 in both directions, the C supervisor can submit ticket 1 to a fresh resident loop. The sole permitted acknowledgement is idle (2). Guard loss, incomplete evidence and stale records must not produce an idle reply. The loop remains alive during the other 199 exchanges. The supervisor closes the owner guard and joins the loop on exit. This diagnostic does not submit an allocation or assert durable storage. Its first exchange and live authority must belong to the same pair. Global withdrawal terminates the foreground diagnostic and its loop together.

Run 17 used the duplex-ci-02 GCC release binary with SHA-256 `56e2663de0f26bbfdbffe3a9cfb56ecd1df7f19ec3f6ffd1d8d36e5515ba1e47` on both sides. Both supervisors recorded one idle reply, completed all [200 exchanges](m2-duplex-17.csv) and joined their resident thread. Each of the four directional stream hashes matched the receiver and an independent encoding for binding 60017. B sampled a direct path. The diagnostic still has no allocation authority.

| Initiator | p50 ns | p95 ns | Maximum ns |
| --- | ---: | ---: | ---: |
| A | 6284527 | 8819577 | 13169452 |
| B | 6321634 | 10473647 | 53111750 |

On A the interval between starting application I/O and validating both ACKs was 95,751,674 ns. On B the interval from waiting for incoming records through writing both ACKs was 11,693,972,241 ns, including waiting for the launcher to start A. Neither interval isolates TLS negotiation.

The duplex-ci-02 and duplex-arm-02 builds checked the original 404 rows plus eight local binding cases. The combined proof audit covered 77 declarations. CBMC passed 35 properties and reached eight witnesses. Thread scheduling, system calls and TLS remain external assumptions. The four sanitizer runs passed after four pre-main layout conflicts for TSan.

Run 18 kept fresh TLS identities but sent binding 60017 to a listener expecting 60018. Both 48-byte HELLO records arrived intact. B returned status 1 before sending either ACK. Both response streams were empty. A waited until its external eight-second limit (status 124). Neither side reported idle. This demonstrates rejection on B. A still needs a bounded application-level response deadline. The temporary forwards, containers and independent engine were removed after each attempt.

## Response deadline

For the diagnostic, allow 30 seconds for B to wait for the launcher and receive both initial records. A has three seconds for its initial exchange. Use a fresh three-second budget per paired request and response, shared by both lanes and all partial reads or writes. No deadline restarts after a short read or interruption. Reject a failed clock, a sample before the start, or a sample at or after expiry. These are test limits. The outer 45-second alarm remains a last resort.

The duplex-ci-03 and duplex-arm-03 batches covered 81 Lean declarations, 45 CBMC properties, ten witnesses and 419 trace rows. A separate pipe test keeps the writer open after a single byte. The two-byte read must consume that byte and time out without returning success. The AMD64 detector controls passed after nine TSan pre-main conflicts.

Run 19 used the AMD64 release binary `112fcef9cb4b02e4733e3a06f720f76024938607e2ef3ce40ea6e283b55e1ed5`. A sent binding 60018 to a listener expecting 60019. The two HELLO digests matched across endpoints. Both response streams were empty and neither process reported idle. Both returned 1. The launcher measured 3.005850 seconds on A from starting the local TLS wrappers to process exit. The eight-second external timeout did not fire.

Run 20 replaced both endpoints and used binding 60020. Both peers reported idle, completed [200 requests](m2-duplex-20.csv) and returned zero. The four stream hashes matched the receivers and the expected encoding. The peer status sample on B reported a direct path. A measured 121,425,973 ns until both ACKs passed. B waited 12,866,811,341 ns including launcher delay. Both temporary deployments were removed.

| Initiator | p50 ns | p95 ns | Maximum ns |
| --- | ---: | ---: | ---: |
| A | 5553589 | 7436397 | 50342114 |
| B | 5704441 | 7246382 | 48398156 |

## Per-write budget

A single writer shares [one budget](m2-pace.md) across all outbound application records for the lifetime of the diagnostic. The budget starts before the local handshake. Each nonblocking write, including retries, must have its own permit after polling. Local supervisor messages are outside the network budget. A failed or regressing clock closes the session. The separate host deadline covers deployment and cleanup. Byte counts here exclude TLS framing and overlay traffic.

In [run 21](m2-duplex-21.csv), both C peers reported 3,248 bytes sent per lane and entered idle. All four stream digests matched both the peer and the expected bytes for binding 60021. The peer status sample on B reported a direct path. The release digest was `642b4a1b34e935b0b565b9317721e561dc52ef1cd19ac203737a1e855a9547b1`. The duplex-ci-04 and duplex-arm-04 batches covered 97 Lean declarations, 132 CBMC checks, 12 witnesses and 425 trace rows. All detector controls passed after seven TSan pre-main conflicts.

| Initiator | p50 ns | p95 ns | Maximum ns |
| --- | ---: | ---: | ---: |
| A | 50877673 | 54082156 | 55559290 |
| B | 51070449 | 53399941 | 95129513 |

The median rose from about 6 ms in run 20 to about 51 ms in run 21. The responder now needs a separate write permit for its next request immediately following its reply. These observations alone do not identify the cause of the extra delay.

## Adjacent writes

Keep requests 1 and 2 independent so each side can finish binding. After checking a request numbered 2 through 199, the responder writes its reply and its own next request together, in order, on each lane. The final reply is single. Preserve the same 200 record sequence, application byte budget and original response deadline. Start the next request timer before writing either lane. The timing includes the preceding reply when it shares the write.

In [run 22](m2-duplex-22.csv), both endpoints reached idle and returned zero after 200 requests. Each reported 3,248 bytes per lane. All four streams matched their peers and the independent encoding for binding 60022. B sampled a direct path. The new release digest was `68c650f297d51e417e1f51da571abb4ec38f17df46d9d502160e7878f7df53d0`. The duplex-ci-05 and duplex-arm-05 builds covered 100 Lean declarations, 135 CBMC properties, 12 witnesses and 430 trace rows. Sanitizers and controls passed with 23 pre-main TSan conflicts.

| Initiator | p50 ns | p95 ns | Maximum ns |
| --- | ---: | ---: | ---: |
| A | 5458527 | 6933111 | 8626010 |
| B | 5561385 | 7286853 | 46807884 |

Median latency returned to about 5.5 ms with the same permit limits. This is one run per configuration with different live connections. It does not establish a general performance ranking or sustained throughput.

## Single-object exercise

Reserve one private staging area per peer. Freeze the authenticated generation, diagnostic job and attempt, policy, operation, object, block, version, slot and total. The source and receiver independently check the fixture against pinned SHA-256 values. Each byte at offset i has value i modulo 251. Each receiver must also verify the full 48-byte header against its own expected metadata before reading a span. Each span contains at most 16,384 bytes. Advance only after an exact read under the same authority. A final receipt permits a verification reply only. This fixture never publishes data.

Exercise 8 KiB, 64 KiB, 256 KiB and 2 MiB, 16 operations per size and direction. Measure the delivery through the verification reply separately from setup. Each record and payload write consumes an outbound permit. V01 and V10 bound the cursor, V02 through V05 bind the operation, V08 stops new work on failure. V06 and V09 leave failed staging private until process teardown. Identity, OS buffers, SHA-256 and transport delivery are external assumptions.

For the live matrix, append `objects` to the two peer arguments. The local tests use one repetition per size and direction with socket pairs. Both paths invoke the system `/usr/bin/sha256sum` on a pipe. Reproduce an independent input by generating exactly N bytes with `LC_ALL=C awk -v n="$N" 'BEGIN{for(i=0;i<n;i++)printf "%c",i%251}'` and piping the output to `sha256sum`. The intentionally repetitive fixture checks framing and byte accuracy. It cannot establish incompressible capacity or residency.

The duplex-ci-06 and duplex-arm-06 batches audited 128 Lean declarations, 146 CBMC properties, 14 witnesses and 442 trace rows. All four detector controls passed after 15 TSan startup conflicts. Run 23 used release digest `545e834a601a418be5a40cc2031dfd7da667af7f096841abfa5cbf49b77d1f80` with fresh TLS identities and binding 60023. B sampled a direct path. Both peers reached idle and returned zero. The [paired rows](m2-object-23.csv) matched all 128 operation identifiers, directions and lengths. Each sender counted the following application bytes.

| Component | Bytes per direction |
| --- | ---: |
| Unique scheduled payload | 38,928,384 |
| 2,384 span headers | 114,432 |
| Data handshake and short exchanges | 3,248 |
| Total data stream | 39,046,064 |
| Control handshake and short exchanges | 3,248 |
| 64 verification replies | 1,024 |
| Total control stream | 4,272 |

Each row below covers 16 transfers. Measure from the source after fixture creation and source verification until the peer verification reply arrives. Nearest-rank p95 is the maximum for 16 observations. All times are whole monotonic milliseconds.

| Payload bytes | Sender | p50 ms | Maximum ms |
| ---: | --- | ---: | ---: |
| 8192 | A | 53 | 56 |
| 8192 | B | 56 | 61 |
| 65536 | A | 30 | 57 |
| 65536 | B | 40 | 70 |
| 262144 | A | 114 | 122 |
| 262144 | B | 100 | 161 |
| 2097152 | A | 653 | 1347 |
| 2097152 | B | 802 | 928 |

Source write times include permit waits and pipe backpressure. Source verification is included in setup. The source performs no extra digest pass after writing. Receiver read times include waiting for the source. Receiver verification covers a byte comparison and digest check. Queue wait, transport overhead, retries below TLS, saturated cancellation, publication and recovery remain separate measurements. The 45-second alarm included launcher delay on B. Its wrapper elapsed time was approximately 44 seconds.

## Sustained transfers

Within each fresh binding select A to B, B to A, or both. Each mode runs three successive rounds with one outstanding 2 MiB object per active sender and 32 objects per direction per round. Operation numbers 129 through 320 separate sender, round and index. Each concurrent worker owns a distinct buffer. One sends payloads and waits for receipts. The other verifies payloads and sends receipts. Serialize write authorization and debit the same clocks throughout. Do not reset the budget between rounds. A mismatch invalidates the joint run. The fixture measures transport only and cannot publish a slot.

The final argument selects `a2b`, `b2a` or `both`. Runs 24 through 30 allowed 210 seconds per sustained diagnostic including the initial wait on B, with ten seconds per object. The receiver checks every byte and its digest before acknowledging. A mutex serializes permit decisions and a separate mutex prevents concurrent hash helpers inheriting each other's pipe writers. Each lane has one writer. Joins precede counter reconciliation. The offline test includes one simultaneous object per sender. The OS schedule and hashing subprocess are outside the symbolic operation and accounting model.

The duplex-ci-07 and duplex-arm-07 batches audited 132 declarations and exercised 155 CBMC properties, 16 witnesses and 460 trace rows. AMD64 sanitizers passed after 26 TSan startup conflicts. The GCC release digest was `23ed676022db638dd04d3813767fe24c78b984160d3fd69cff5210d8a354182b`.

[Run 24](m2-flow-24-incomplete.csv) failed during the third A to B round. A measured 20,100 and 56,953 ms for the first two rounds and exited with status 1 after reporting 69 sends. The collected B output contained 64 completed receives and no final process status. The sample cannot establish what happened to the last five operations on B. Exclude the whole run from successful throughput results.

Run 27 stopped during certificate retrieval before the workload. The table reports local monotonic intervals in milliseconds, starting before thread creation and ending after the last receipt and join. For each round divide the aggregate payload by the longer interval. The clocks are independent. The intervals exclude authentication and warmup.

| Run | Direction | Round | A ms | B ms | Payload MiB/s |
| --- | --- | ---: | ---: | ---: | ---: |
| [25](m2-flow-25.csv) | B → A | 0 | 31060 | 31117 | 2.057 |
| 25 | B → A | 1 | 25263 | 25244 | 2.533 |
| 25 | B → A | 2 | 23282 | 23293 | 2.748 |
| [26](m2-flow-26.csv) | A → B | 0 | 21149 | 21146 | 3.026 |
| 26 | A → B | 1 | 27642 | 27640 | 2.315 |
| 26 | A → B | 2 | 52214 | 52209 | 1.226 |
| [32](m2-flow-32.csv) | Both | 0 | 102596 | 102514 | 1.248 |
| 32 | Both | 1 | 103031 | 103033 | 1.242 |
| 32 | Both | 2 | 100716 | 100717 | 1.271 |

Each active direction completed 32 distinct operations per round with 67,108,864 payload bytes, 196,608 bytes of segment headers and 512 receipt bytes in reverse. Runs 25 and 26 used the original deadlines. Run 32 used the revised deadlines below. The nine accepted rounds account for 805,306,368 verified payload bytes across 384 operations. The fixture repeats identical content. The counts distinguish operation identities within each binding. No application retries occurred. Both processes returned zero on each accepted run. Sampled paths were direct. The totals omit lower-layer framing and retransmissions. Peak resource use requires separate instrumentation.

[Run 28](m2-flow-28-incomplete.csv) ended with status 1 on both endpoints before the first round completed. Both logged 21 A to B and 32 B to A operations. Neither process identified the failing call. Exclude all of these operations from the successful totals.

[Run 29](m2-flow-29-incomplete.csv) ended with status 1 on A after 185 reports. A measured 49,025 and 68,339 ms for rounds zero and one. By the time the collector reached B, its temporary endpoint was gone. Exclude the run. Subsequent collectors return the logs on each existing process connection.

[Run 30](m2-flow-30-incomplete.csv) returned 96 observations and status 1 on each endpoint. The first round took 50,685 ms on A and 50,678 ms on B. Exclude the run. No precise failure site was recorded.

From run 31, bound each whole object by 30 seconds including preparation, pacing, verification and receipt. Keep 10 seconds for the single-object matrix. The slowest complete unidirectional round took 52.214 s for 64 MiB. Allow twice that duration for each of three simultaneous rounds and round the total up to 360 seconds for setup. Heartbeats and reads cannot refresh either deadline. Preserve the original failed trials and check the same exact counts and content. Record the failing operation and elapsed time on abort.

Batch `duplex-ci-09` on Linux AMD64 audited 135 declarations and compared 470 trace rows. CBMC passed 156 properties and covered 16 witnesses. GCC 13 and Clang 18 passed debug and release builds. All four sanitizer checks passed with their negative controls. The log counted 35 TSan startup conflicts before successful executions. The release binary SHA-256 was `e9ef729252786fc2cb12a57ee01cdaf16088225cb8d4fdfe2fde2519af4470b7`. This revision has no native ARM64 result.

[Run 31](m2-flow-31-incomplete.csv) failed after 72 reports on each side. Round zero took 113,820 ms on A and 113,837 ms on B. Operation 228 reached the time limit at 30,013 ms on B and 30,019 ms on A. The reverse operation 198 also failed at 4,499 ms on A and 3,907 ms on B. Both processes returned 1. These elapsed times identify the expired operation but do not isolate the network or scheduling cause.

## Paired slot exchange

Select `swap` on both endpoints. Each process has one 2 MiB active slot and one 2 MiB temporary slot. Fill the originals once, with byte i equal to i modulo 251 on A and (i + 1) modulo 251 on B. Check the pinned digests before sending and after receiving. Reuse the committed bytes for the next pair. The original data is never regenerated between pairs. The no-argument replay checks two consecutive swaps.

A requests a reservation and waits for B to confirm. Each peer sends its active slot and receives into its temporary slot concurrently. The receiver acknowledges only a complete verified object. Each peer joins both transfers before advancing. A sends COMMIT and waits for COMMITTED. A then changes both object locations with a single parity update. B keeps the old slot until SETTLE. Both processes overwrite every byte of the retired slot through volatile stores and read back zeros. B returns ERASED before A can issue the next request. Each side transmits three 16-byte negotiation records and one 16-byte object receipt per pair.

The attempt has two fixed object IDs, one immutable version and a single outstanding pair. The operation distinguishes successive slot incarnations. The sole application observer is the test supervisor. No borrowed views, durable decisions or external allocations exist. A failed run discards both synthetic objects. The exercise does not provide recovery from ambiguous commits, storage durability or lease renewal. The Lean and CBMC checks cover phase admission, identity and slot alternation. They assume genuine I/O evidence. Thread scheduling, TLS and the physical effects of erasure are outside these proofs.

Use the same 360-second total and 30-second object deadlines as the sustained calibration, with a 45-second outer check on each pair at control exchanges. Measure each round from before the first preparation through the final settlement, including per-pair output. Transfer times include backpressure and verification. Both roles record their local time between receipt completion and processing the commit acknowledgement. B measures settlement from sending that acknowledgement through sending ERASED.

Linux AMD64 batch `duplex-ci-13` checked 143 Lean declarations, 485 trace rows, 169 bounded properties and 18 coverage witnesses. GCC and Clang passed debug and release builds. Four sanitizer controls passed after 11 TSan startup conflicts. The GCC release SHA-256 was `a7fd7aa243bd85c32b5da9b2db31e15e61ac9065183c914a4e536cdd7bd8d8b2`.

[Run 33](m2-swap-33-incomplete.csv) ended with 94 settled pairs on each side. B hit the 360-second process alarm during pair 95 and returned 142. A returned 1. The sampled path changed from direct to relay. Exclude this run, including the first two rounds. A subsequent sample returned to direct. Recalibrate on a fresh binding before using any results for capacity planning.

Run 34 completed all 96 pairs on both endpoints with zero exit status. All path samples were direct. The [pair timings](m2-swap-34.csv) and [individual movements](m2-move-34.csv) agree on operation numbers 321 through 512, directions and lengths. Each direction carried 201,326,592 verified payload bytes. Each process wrote 201,919,664 data-lane and 9,392 control-lane bytes including warmup. Local pair durations sum the four measured stages. Columns below use milliseconds and nearest ranks.

| Round | A total | B total | A p50 | B p50 | A p95 | B p95 | A max | B max |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 93364 | 93355 | 1700 | 1701 | 7522 | 7524 | 8873 | 8872 |
| 1 | 83992 | 84013 | 1447 | 1446 | 10588 | 10532 | 12796 | 12777 |
| 2 | 45802 | 45782 | 1452 | 1451 | 1615 | 1616 | 1692 | 1690 |

The slowest round averaged 2.917625 seconds per pair. At that rate 768 pairs would take 2,240.736 seconds before initial fill, application work and cleanup. Measure initial fill again on the current path before sizing a larger experiment.

## Blocked data and local withdrawal

The `pressure` diagnostic stops consuming data after the warmup, keeps attempting metered writes of synthetic zero padding and uses the independent control stream for lease evidence. Each side expects the next peer sequence and the current binding. A local observation gap of 30 seconds expires the test lease. Both endpoints must see the data writer blocked at each scheduled control exchange. Count kernel poll observations separately from bytes accepted by the write descriptor. Padding has no application value.

[Run 35](m2-pressure-35.csv) used 13 renewals spaced five seconds apart. A continued making progress until about 20 seconds into the run. Both workers reported local withdrawal within a single millisecond tick, but A recorded only around 45 seconds of unchanged writes. Retain the measurements as calibration only. The initial release digest was `d4ad83c4be020202c12a8c6968fd645bcd2536c90a119a0444b9826030ebaeb2`.

The revised test requires 24 valid renewals, a blocked descriptor at withdrawal and at least 65 seconds since the last successful data write. Each supervisor closes the metering state, confirms a second permit cannot be issued, signals the resident through its owner pipe and requires a hangup on the reply descriptor within one second. A stalled reader can block the TLS adapter without stopping the control peer. The offline test uses one short cycle and synchronizes teardown on a private socket.

The measured withdrawal interval covers local notification and the close of the resident response pipe. A zero value means the observations fell within one millisecond tick. The peer process and TLS wrapper may still hold buffered bytes. Neither host resource reclamation nor end-to-end physical memory return is measured here. This exercise uses test leases and synthetic padding with no live allocations.

Linux AMD64 batch `duplex-ci-16` audited 149 declarations, compared 497 trace rows and passed 172 bounded properties with 19 witnesses. GCC and Clang passed debug and release builds. All four sanitizer controls passed with 10 TSan startup conflicts recorded. The GCC release SHA-256 was `3e1d1532c3472f5cc8fd49ad573dbecbeb8d71e959eb22d53a8201cc7a286bb7`.

[Run 36](m2-pressure-36.csv) passed with 24 matched renewals per peer and zero exit codes. The last successful padding writes preceded withdrawal by 117,000 ms on A and 119,921 ms on B. The longest local control waits were 15 and 12 ms respectively. Both response pipes closed in the same tick as the withdrawal request. Each peer wrote 3,632 control bytes including warmup. Data writes including warmup totaled 12,094,640 bytes on A and 216,240 bytes on B. These are application writes into the transport. No payload credit is granted.

## Loss of a single lane

Use the same GCC release as run 36. On A, bound just the selected OpenSSL client with `timeout -v -k 1 13`. The other lane retains the normal wrapper timeout. Run the pressure test in fresh containers with new credentials and a new generation on each attempt. Require two successful certificate checks, IDLE, two valid renewals followed by the selected termination diagnostic on A and nonzero process status at both endpoints. Reject any third renewal, successful byte summary or successful local withdrawal result.

| Run | Stopped on A | Role | First renewal ms | Second renewal ms | Padding bytes at second | Wrapper duration ms | Exit |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 37 | Data | A | 5009 | 10009 | 12361728 | 13007 | 1 |
| 37 | Data | B | 5008 | 10004 | 196608 | 23050 | 1 |
| 38 | Control | A | 5010 | 10007 | 12894208 | 13010 | 1 |
| 38 | Control | B | 5005 | 10004 | 212992 | 19337 | 1 |

Both cases met the rejection criteria. Wrapper durations include unequal setup waits. They cannot establish cross-host detection latency. A closure of a TLS client can disrupt both directions of that lane.

### One-way data interruption

Keep both TLS clients and the entire control path unchanged. On A only, put a bounded reader between the data client output and descriptor 5. After the selected prefix leave the pipe open with no further writes for 17 seconds. Run 39 used an unavailable utility and is excluded. Run 40 used the installed `head` utility once for 48 bytes and 200 times for 16 bytes each. Run 41 used a zero-length prefix. These checks simulate lost delivery at the authenticated application input.

Run 40 admitted the 3,248-byte prefix. Both peers reported IDLE and initiated 100 complete exchanges each. Operation 1 sent 8,192 bytes from A to B with an acknowledgement after 51 ms on A. B reported a 40 ms read and 4 ms check. Neither side completed operation 2 in reverse. The exit status was 1 on both sides and neither printed final byte totals.

Run 41 withheld even the initial data response from A. TLS checks succeeded on both lanes at both peers. B logged a handshake. Neither peer entered IDLE or completed a single short exchange. Both returned 1. A took 3,005 ms including wrapper overhead.

Run 42 used new endpoints, distinct credentials and generation 60042 with unrestricted delivery. Both reached IDLE and returned 0. Each endpoint initiated 100 valid short exchanges and wrote exactly 3,248 bytes per lane. A and B recorded median round trips of 5,460,360 and 5,480,157 ns respectively. This checks fresh admission after loss. It does not resume an unresolved transaction.

## Resident confirmation of exchanges

The `swap` path now sends four local completion records per pair after binding ticket 1. Ticket numbers 2 through 385 identify the reservation, verified transfer, commit and settlement of pairs 1 through 96. For each phase the supervisor requires both transports to remain open and waits for the resident worker to return the expected state. The local pipe exchange shares the pair deadline. The directory parity change requires a settling reply. The next reservation requires an idle reply after retirement.

A successful 96-pair run therefore includes 4,608 bytes of local completion records and 384 reply bytes on each endpoint in addition to the binding exchange. These local bytes are excluded from network counters. The supervisor remains responsible for the truth of its evidence. The resident verifies the sequence and state transitions without inspecting slot contents.

Linux AMD64 batch `duplex-ci-17` audited 153 declarations, compared 517 trace rows and passed 178 bounded properties with 20 witnesses. GCC and Clang passed both build profiles. The four runtime checks passed with four TSan startup conflicts. The release SHA-256 was `2349e545be4ce1b34b00acc37b829a44a89f186ceac8aaa16ee9d899f3862113`.

Run 43 passed on both workers. All sampled paths were direct. Both processes completed [96 pairs](m2-swap-43.csv) and agreed on [192 transfers](m2-move-43.csv). Each wrote 9,392 control and 201,919,664 data bytes including warmup. The measured intervals include resident confirmations. They span different network conditions from run 34 and cannot isolate the cost of a local confirmation.

| Round | A total ms | B total ms | A pair p95 ms | B pair p95 ms | A max ms | B max ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 114962 | 114880 | 8488 | 8488 | 8701 | 8661 |
| 1 | 130016 | 130079 | 7984 | 7983 | 10027 | 10029 |
| 2 | 101683 | 101682 | 4749 | 4748 | 4811 | 4811 |

Using the slower endpoint of the slowest round gives 4.06496875 seconds per pair. The projected time for 768 pairs alone is 3,121.896 seconds before initial fill and other work. Three times that estimate exceeds a two-hour authorization. Recalibrate before scheduling the larger experiment.

### Per-object I/O wait

A separate `wait` record carries operation ID, transmit flag, data readiness, control readiness and rate-limit sleep, in that order. Durations use monotonic nanoseconds. Each transfer thread counts only its own poll intervals, including interrupted calls. The measurement includes scheduling and syscall overhead. It excludes hashing pipes, mutex contention, TLS relay queues and kernel retransmissions. Never add parallel thread times to derive wall time. Reversed samples or a cumulative duration reaching the reserved unsigned maximum invalidate the exchange.

### Sustained transfer memory

For each 32-object round, sample the container cgroup before and after transfer without resetting shared counters. A `memory` record gives round index, classification, memory limit, swap limit, starting peak, ending current use and ending peak in bytes. A new lifetime high (2) occurred within the sample interval. An unchanged high (1) only bounds the round from above. Both include helpers and prior allocations. Neither measures host physical residency. An unavailable counter produces an explicit missing record and leaves memory acceptance open. Inconsistent readings, nonzero swap allowance or divergence from the 256 MiB test limit invalidate the measurement.

### Application bytes by round

Each `account` row contains a zero-based round, outgoing and incoming object counts, data sent, data received, acknowledgements sent and acknowledgements received. Count bytes actually returned by successful writes and reads. Check both directions after the transfer threads join. Each object contributes 2,097,152 payload bytes, 128 headers of 48 bytes and one 16-byte acknowledgement travelling the opposite way. A mismatched count or any surplus byte invalidates the round. Idle directions must have zero corresponding traffic. The one-object window performs no application retransmissions. Transport retries and TLS overhead remain outside these counters.

See [run 46](m2-peak-46.csv) for the preceding bidirectional container high-water measurements.

### Formal M2 reservation state

The [serialized meter](../tests/duplex/live.h) keeps the last observed elapsed millisecond and two independent ready times. Initialize all three to zero once per authorized direction. A wait advances the observation without spending either lane. Revocation, a regressing clock, stale calibration or loss of cleanup time permanently closes both lanes. The owner must keep this state across reconnections and serialize updates. The [replay](../tests/duplex/live.c) exercises the formal profile without granting it to a network peer. Existing diagnostic sends retain the two-hour profile.

### Recalibrating the swap workload

The original swap diagnostic retains its 360-second alarm. Attempts 51 and 52 ended before the third round completed and remain excluded. A separate `swap-cal` mode budgets 720 seconds for the same three rounds of 32 pairs. This allows three 200-second rounds and 120 seconds for binding and variation. Keep all individual progress deadlines, receipt and cleanup checks. Report a timeout as a failed attempt. Never combine partial runs or use the alarm value as a measured duration. Recompute the formal budget from complete observations.

Run 53 used the Linux AMD64 GCC release executable from duplex-ci-29 (SHA-256 `beee21eeaa5ed95d04eb3f99853d1088a5b28882abf178ce90b054b10e1343a5`). The sampled path changed from direct to relay and back to direct. Both peers reported 10 settled pairs and 21 completed object transfers, ending at operation 341. Neither peer completed a 32-pair round. Both returned status 1. The failure cause is unresolved. The path change alone disqualifies this attempt, so no timing from it enters the formal budget. Both workers, temporary forwards and the temporary engine were removed.

For each attempt, the [path replay](../tests/duplex/live.c) starts at zero. A trusted observer labels a direct sample 1, an explicitly permitted relay 2 and missing or unauthorized evidence 0. A change or invalid observation sets state 3 permanently for this attempt. State zero supplies no evidence. The replay includes the direct–relay–direct sequence from run 53. Agreement across samples cannot establish path continuity between observations or replace the completion and timing checks.

### Swap recalibration 54

Both resident peers completed [96 settled pairs](m2-swap-54.csv) and matched [192 object movements](m2-move-54.csv). All 11 paired path observations reported direct connectivity. Both peers verified the two TLS channels and returned status zero. The Linux AMD64 release executable from `duplex-ci-30` matched the run 53 executable byte for byte. Both temporary workers and forwards were removed.

| Round | A elapsed ms | B elapsed ms | A slowest pair ms | B slowest pair ms |
| --- | ---: | ---: | ---: | ---: |
| 0 | 92953 | 92948 | 4223 | 4224 |
| 1 | 149021 | 149676 | 14203 | 14204 |
| 2 | 135361 | 137888 | 11760 | 11717 |

Each endpoint wrote 9,392 control bytes and 201,919,664 data bytes, including warmup. The slowest 32-pair interval was 149,676 ms. The exchange component alone projects to 3,592,224 ms for 768 pairs, or 10,776,672 ms with the threefold margin. This excludes initial fill, setup and cleanup. The fixture uses repeatable payloads. It does not establish high-entropy pool throughput or account for TLS and transport retries.

### Withheld content diagnostic

Mode `withhold` uses one volatile 2 MiB object and a fresh session. A generates the payload, keeps its expected SHA-256 and sends the object to B under operation 513. After B verifies it, A wipes its slot and reads an independent local control. Under operation 514 B initially returns only metadata. No payload bytes may arrive before release. A then releases that same operation, reads all 128 spans and checks the digest. The receiving resident can advance to preparation only after this check. A duplicate completion must not commit again. Both peers wipe their slots. This is a one-object transport diagnostic without a pool placement or physical residency claim.

Run 56 used the GCC release from Linux AMD64 batch `duplex-ci-32`. Both endpoints confirmed zero target bytes during the metadata-only response and exactly one accepted 2,097,152-byte return after release. Both reached idle, completed the final control exchange and exited successfully. Each endpoint wrote 3,376 control and 2,106,544 data bytes including warmup. The one paired observation was direct. The test exercises one predetermined object before modification. It does not demonstrate random selection from a sealed pool or post-modification withholding.

### Corruption before commit

Mode `corrupt` changes one bit in the returned slot at A after the transport acknowledgement and before resident preparation. A second successful digest calculation must show a mismatch. A hashing failure cannot satisfy the test. Both peers must reject the completion, observe their resident reply pipes close without a phase advance, wipe their slots and reconcile application bytes. A successful diagnostic means zero committed payload. The normal `withhold` mode also rechecks the slot before preparation.

Run 57 on Linux AMD64 used `duplex-ci-33`. A changed the low bit of the last byte. B confirmed its retained block still matched. Both endpoints reported one injected bit, zero published bytes and zero commits for request 514. Each wrote 3,376 control bytes and 2,106,544 data bytes including warmup. The paired path sample was direct. Both temporary workers, forwards and the temporary engine were removed. This diagnostic discards both copies without attempting repair.

Mode `wrong-page` replaces page 511 of the staged return with page 0 of the same block. Both pages are 4,096 bytes. The injector first verifies they differ. The logical length, object reference and transport acknowledgement stay unchanged. On mismatch the entire 2 MiB staging slot is quarantined until wiped. The fault diagnostic reports the affected operation, target page, quarantined bytes, published bytes and commit count.

Run 58 used Linux AMD64 batch `duplex-ci-35`. Both endpoints reported `wrong-page 514 511 2097152 0 0`. B still had the verified source. A detected the substituted page before publication, and both residents stopped. The paired observation was direct and both temporary workers and forwards were removed. Recovery from a second copy remains untested here.

### Old version header

Mode `old-version` stores a complemented 2 MiB object at version 2 using operation 515. A clears its staging slot and requests that version under operation 516. A current first span must pass the header check. B then sends a 48-byte header with only its version changed to 1. Both sides require rejection before payload and stop the resident without committing. This checks an old version label, not stale content mislabeled as current.

Run 59 used Linux AMD64 batch `duplex-ci-38`. A and B both reported operation 516, expected version 2, received version 1, 48 header bytes, zero returned payload and zero commits. B wrote 3,296 data bytes including 3,248 warmup bytes. Both workers and the temporary forwarding configuration were removed.

### Old content under current headers

The old-content diagnostic records the original digest only on A. A sends the complemented version to B and wipes its slot. The test provider on B deliberately reverses the complement and returns 128 full spans with version 2 in every header. A requires a successful hash that matches the original and differs from the current version. A missing digest or a mismatch against both versions fails the diagnostic. Neither a positive completion receipt nor a resident commit is permitted.

Run 60 used Linux AMD64 batch `duplex-ci-39`. Both peers recorded 2,097,152 stale bytes transferred, zero published bytes and zero commits on request 516. Each data lane wrote 2,106,544 bytes including warmup. Both workers and temporary forwards were removed.

### Interrupted data stream

In separate half-block and truncated-span trials A closes its data writer after 64 complete 16 KiB spans, or one byte before the end of span 64. The receiver must observe EOF at the selected offset. A timeout, arbitrary I/O failure or a short header fails the test. Only the independent control stream carries the terminal exchange. Both original slots must still match their respective digests when the staging slot is cleared. No directory change is permitted. The diagnostic releases the original slots only at teardown.

Use dedicated deterministic bytes 128 through 254 for these two fault fixtures, with a one-position shift between the old slots. This avoids interactive command characters in the fixture body when the TLS client must honor input EOF. Reject any unexpected command event and compare every received byte. Never use an interactive transport for arbitrary application payloads. The EOF adapter must give the sending worker the sole data input writer. Other modes keep their ordinary noninteractive transport.

Attempts 61 and 62 failed and are excluded. The first did not bind. The second produced an unexpected TLS client command event with the earlier fixture. Linux AMD64 batch `duplex-ci-42` then passed both socketpair cases. With the dedicated fixture, runs 63 and 64 observed EOF on B and matching byte counts on A. The control stream remained available for the abort exchange. Both peers checked the original slots after clearing staging. Neither case published data or committed a change. Workers and forwards were removed after each attempt.

| Run | Mode | Payload bytes | Data bytes including headers, excluding warmup |
| --- | --- | ---: | ---: |
| 63 | half | 1048576 | 1051648 |
| 64 | truncated | 1048575 | 1051647 |

### Disconnect before a decision

Mode `before` cuts the data stream after binding and before a reservation. Mode `prepared` transfers two 2 MiB candidates in opposite directions and verifies both before closing the data writer. Both peers must confirm the same phase over control. The coordinator has issued no commit decision. A participant with a decision or an unknown decision cannot take this abort path. The receiver checks EOF, both residents stop and both original slots are rechecked after clearing staging. The independent control exchange must finish before releasing the originals.

Runs 65 and 66 used Linux AMD64 batch `duplex-ci-43`. Run 65 stopped at idle with no payload transfer. Run 66 stopped at prepared after each side sent and verified one complete 2 MiB candidate. Both ended with zero commits and zero newly visible bytes. Including warmup, each peer wrote 3,280 control and 3,248 data bytes in run 65, then 3,360 control and 2,106,544 data bytes in run 66. Both paired observations were direct. The temporary workers and forwards were removed.

### Missed control replies

The lost-promise and lost-settlement modes keep one generation and decision number throughout a prepared exchange. In the first case B records the promise but suppresses its response. A queries the same decision before publishing. In the second B erases the old slot and settles but suppresses its response. A retries the same settlement. Only a strict phase increase can publish or release a slot. Both peers must verify the new contents and reconcile one transfer per direction. These faults suppress one application response while both authenticated channels remain live.

Both modes passed separate direct A–B trials on Linux AMD64 with mutual TLS. Per trial each peer reported one publication, one release and retained phase 4. Each direction carried 2,106,544 application data bytes including warmup and span headers. Control traffic was 3,424 bytes from A and 3,408 from B. This measures in-session reply recovery only. Socket loss after a decision and restart recovery require separate evidence.

### Data EOF across the decision boundary

Two more trials cut the A to B data stream. B observes EOF after recording a promise without replying, or after accepting publication before settlement. The peers retain their last known phases. The only expected pairs are prepared/promised and published/published. The control channel exchanges the retained records for the test observer. Both workers close the view and stop without settlement. Both slots must still match their original or candidate contents before teardown. No quarantined slot becomes available for reuse during the trial.

Both direct Linux AMD64 trials passed with mutual TLS. The observer used a separate barrier before closing the data writer and exchanged records over the surviving control stream. Each direction carried 2,106,544 data bytes, including the probe and framing. The promise trial used 3,376 control bytes per direction and recorded phases (1,2) with zero publications. The publication trial used 3,392 and recorded (3,3) with one publication. Neither trial released a slot before teardown. This covers a data stream EOF with live control. Simultaneous loss of both channels is outside this fixture.

### Full M2 supervisor sequence

Keep the calibration sequence capped at 96 pairs. In a fresh resident session reserve ticket 1 for binding, then allocate four consecutive completions per operation. Operations 1–384 cover initial placement, 385–768 cover the first exchange pass and 769–1152 cover the second. Verify each phase reply and reject a replay at the pass boundary. The sequence test does no payload IO and grants no execution window.

In Linux AMD64 batch `duplex-ci-50`, both resident loops reached idle on ticket 4,609 in all four compiler configurations. A separate session replayed the reservation from operation 385 at operation 769. Both residents stopped with no phase reply.

### Pool transfer identities

Use a dedicated frame constructor for the full M2 object. Operations 1 through 384 send initial V blocks from A. Each of the next 768 supervisor operations has two directions. Give each direction a unique wire number, from 385 through 1920. Keep block numbers zero-based and the object identifier nonzero. Carry the generation, job, attempt, policy, version and destination slot explicitly. A fill targets a stable slot. Each exchange targets the first scratch slot. The receiver must compare all twelve fields to its independently expected transfer before consuming the span.

Linux AMD64 batch `duplex-ci-52` replayed 245,760 valid spans across all 1,920 transfers. Flipping the low bit in each field separately yielded 2,949,120 rejected headers per build. These counts describe an offline frame replay. No pool payload crossed the network in this check.

### Sparse two-pass payload trial

Use four logical blocks to exercise the full-size frame schedule without claiming full capacity. A starts with U3 and U230. Fill operations 17 and 384 send V16 and V383 from A to B. First-pass operations 388 and 615 exchange the updated U blocks for their respective original V blocks. After A verifies and updates both V blocks, operation 769 sends V383 back for U3. The five selected operations use consecutive local resident cycles. Each peer uses two compact stable buffers and one scratch buffer. Only A generates and transforms payloads. B verifies storage against the supplied digests. Both check the final placement before teardown.

Both Linux AMD64 peers completed the five-operation trial over two mutually authenticated TLS streams on a sampled direct path. The final digest checks found updated V16 and U3 on A, updated V383 and U230 on B. A sent 10,519,728 application data bytes and 3,936 control bytes. B sent 6,313,136 and 3,424 respectively. Totals include warmup and framing. All three buffers on each peer were cleared and checked before release. This diagnostic uses compact buffers and hexadecimal digests. It does not establish locked-pool capacity or full-run timing.

### Concurrent locked mappings

The locked variant runs the same sparse payload trial while both endpoints hold full 784 MiB anonymous mappings. A starts in stable slots 3 and 230, B in 16 and 383. Both begin with scratch slot 384. Pool offsets are zero-based. The wire slot names the logical destination before each publication. Swapping pointers moves the former stable buffer into the scratch role. Require a successful mapping sample before the peer barrier and another after the final checks. Verify the complete wipe and removal before accepting cleanup. This measures concurrent residency with sparse traffic.

With Linux AMD64 build `duplex-ci-56`, both workers simultaneously held 822,083,584 locked bytes. Before and after the five operations each reported the same mapping size, RSS and locked count, with zero swap. Cgroup peaks reached 843,018,240 bytes on A and 831,954,944 on B under separate 1 GiB ceilings. Both verified zero contents before unmapping and zero locked bytes afterward. An earlier attempt lacked a utility for validating cgroup events and was excluded. The successful trial checked those counters with shell builtins. The separate guest regression `guest-ci-14` also passed using the shared mapping reader.

### Matched calibration route

For a 96-pair calibration, fill precisely the B slots needed by the first 96 exchanges. At index i issue fill number 1 + ((5i + 1) mod 384) and pair number 385 + i. Keep the two phases separate. Time three groups of 32 operations in each phase. Each B slot is filled once before its matching exchange. This route also supports an eight-pair diagnostic and the full first pass. Neither the diagnostic nor the calibration counts as a complete M2 trial.

Linux AMD64 batch `duplex-ci-58` checked the fill and exchange block identities, versions and unique destinations for all 384 indices. The offline route check provides no timing estimate.

### Locked calibration progress

Use either eight diagnostic pairs or 96 calibration pairs. First generate local blocks on A and record their digest pairs. Fill the selected B slots with independent originals. Verify and transform the local blocks on A before the swaps. Each exchange must complete both directions, settle the resident cycle and clear the old slot. A then checks and transforms the incoming original. B only verifies storage. Compare final contents on both peers. Record elapsed time for each operation and group, with separate totals for data and control. A progress record cannot advance after a failed verification or a replay.

Linux AMD64 build `duplex-ci-60` passed the eight-pair rehearsal and [96-pair calibration](m2-locked-75.csv). The application logged 192 operations per endpoint. The first 96 rows per endpoint are fills and the next 96 are exchanges. Group clocks restart every 32 operations. Poll and pacing times are thread-local and may overlap. Both mappings remained fully locked at both samples with zero mapping swap. All 24 paired path observations were direct.

| Group | A fill ms | B fill ms | A swap ms | B swap ms |
| --- | ---: | ---: | ---: | ---: |
| 1 | 89,329 | 89,299 | 133,833 | 133,869 |
| 2 | 104,121 | 104,112 | 216,996 | 217,004 |
| 3 | 139,719 | 139,669 | 141,025 | 141,114 |

A sent 403,836,080 data and 34,032 control bytes. B sent 201,919,664 data and 9,456 control bytes. Totals include warmup and application framing. Cgroup peaks reached 844,816,384 bytes on A and 835,276,800 on B. Both endpoints verified the wipe and mapping removal.

The longest individual fill took 15,730 ms and the longest swap took 27,475 ms. Applying the threefold budget to the worst groups gives 36 × 139,719 + 72 × 217,004 = 20,654,172 ms before additional local work. This exceeds the 18,000,000 ms ceiling. The full run remains inadmissible on this calibration.

### Spaced calibration writes

Run 75 showed long waits for the opposite endpoint during several exchanges. To test sensitivity to bursts, space accepted data writes by at least four monotonic milliseconds in the locked calibration workload after warmup. This applies to both the header and the body, including retries after partial writes. Leave the control lane, the common admission gate and the two-hour authorization bound intact. Keep the previous timing rejection on record and assess each new calibration independently.

Linux AMD64 build `duplex-ci-62` completed the eight-pair rehearsal and [96-pair calibration](m2-locked-77.csv). All 25 paired observations were direct. A and B verified both locked mappings, all selected versions and cleanup. Cgroup peaks reached 838,393,856 bytes and 835,354,624 bytes respectively. Byte totals matched run 75.

| Group | A fill ms | B fill ms | A swap ms | B swap ms |
| --- | ---: | ---: | ---: | ---: |
| 1 | 116,430 | 116,403 | 176,040 | 176,027 |
| 2 | 129,480 | 129,431 | 153,590 | 153,578 |
| 3 | 161,267 | 161,324 | 148,937 | 148,932 |

The longest individual fill took 24,601 ms and the longest swap took 17,308 ms. The transfer budget is 36 × 161,324 + 72 × 176,040 = 18,482,544 ms. This is 482,544 ms over the five-hour cap before other work. The worst exchange group was shorter than in run 75 and the worst fill group longer. These samples cannot isolate the effect of write spacing from network variability. Both attempts independently reject a full run.

### Binary manifest entries

Store the two SHA-256 values in 64 bytes per block. The identifier and version bind each entry to the expected object before the receiver uses its digests. For a transfer of one entry the control stream carries two 16-byte identity records, followed by the two binary digests. The first record binds the original and the second binds the updated version. Keep the 32 bytes of wire metadata separate from the 49,152-byte full digest table. For the selected V slots use the global block number, including the 384-block offset.

Run 78 completed eight fills and eight exchanges. Each endpoint reported 822,083,584 locked bytes and zero swap at both snapshots. A sent 5,360 control and 33,655,984 data bytes. B sent 3,824 control and 16,829,616 data bytes. Peak charges were 841,932,800 and 832,233,472 bytes respectively. Both workers exited successfully and both temporary environments were removed. The single path sample was direct on both sides. This short run checks integration only. Admission requires three complete groups of 32 in each phase.

### Two-pass slot selection

The peer selects a stable directory entry by role, pass and position. The second pass on A inverts the first permutation using 77 × 5 ≡ 1 (mod 384). On B it looks up the first destination of the requested U block. Each directory entry points to its current buffer after scratch rotation. The offline `--route-test` traverses 1,536 reads, checks both sides against the wire identities, and rejects a replay after each step. This checks identifiers only.

Run 79 used the first-pass selector for eight real fills and eight exchanges. The two path samples were direct on both hosts. Control and data counts matched run 78. Each host reported 822,083,584 locked bytes and zero swap at both mapping checks. A peaked at 832,086,016 bytes and B at 832,102,400 bytes. Both temporary environments were removed. Second-pass payloads still require a full trial.

### Full locked trial (experimental build, acceptance pending)

Only the owner can launch this test fixture. Run the same executable and path for matched8, matched96 and the full trial. Supply the six positive decimal millisecond measurements after `formal` in this order. Use the slowest complete 32-fill group, slowest 32-swap group, allowance for remaining work, setup allowance, longest single fill and longest single swap. The supervisor must verify freshness, attempt identity, permission and the path before launch. None of these values come from the peer. The worker checks the threefold estimate against the remaining six-hour window, reserves the final 30 seconds, and caps each movement at the greater of 30 seconds and four times its longest sample. The resident and ordinary pacing stop after two hours even if the planned window is longer.

A generates 384 U blocks in place and 384 V blocks through a scratch slot. Both sides verify the current directory and each payload at the end of the fill and each of two exchange passes. A visits all local blocks before starting each set of swaps. Only A transforms bytes. The provider checks incoming bytes in place. Each side carries a 49,152-byte digest table, a 1,536-byte block directory and 384 pointers. The completion cursor on A must reach 1,537. B keeps its application cursor at 1. The 36 group records cover 384 fills and 768 committed exchanges.

Run 80 completed the eight-pair check. [Run 81](m2-locked-81.csv) then recorded three complete groups in both directions on the same executable. All 21 path samples showed direct connections on both ends.

| Group | A fill (ms) | B fill (ms) | A swap (ms) | B swap (ms) |
| --- | ---: | ---: | ---: | ---: |
| 1 | 35,379 | 35,374 | 174,056 | 174,018 |
| 2 | 41,666 | 41,644 | 168,989 | 168,998 |
| 3 | 55,556 | 55,556 | 220,482 | 220,478 |

The ungrouped intervals were 2,703 and 9,123 ms, rounded up. Allow eight times the larger value for four times the blocks and a second pass, plus 120,000 ms for barriers and cleanup. This gives 192,984 ms of local allowance. The longest fill and swap took 4,662 and 22,140 ms, setting progress limits of 30,000 and 88,560 ms. The estimate is 6,151,224 ms. Tripling it and adding 240,000 ms for setup gives 18,693,672 ms. The two-hour resident can end the attempt early.

Run 82 failed during initial fill. Both peers reported group 224 as the last completed group of 32. Neither reported group 256. Both returned status 1. All 21 paired path samples were direct. The two endpoint peaks were 837,324,800 and 832,385,024 bytes. Temporary containers and forwarding were removed. The available logs cannot distinguish timeout, incomplete transfer and failed verification. No readback or capacity credit is claimed.

The next build records failures inside a movement as `abort code operation stage elapsed_ms budget_ms sent_data received_data`. Decode the stage in order as reservation, manifest, transfer, commitment, publication, settlement, application verification or deadline. Code is 8 × (operation − 1) + stage. A failure never counts as a completion.

Run 83 passed the eight-pair test. Run 84 stopped with 96 fills and 71 exchanges recorded. One endpoint reported a relay sample, so the entire calibration was excluded. Subsequent runs request shutdown on the first non-direct path observation.

[Run 85](m2-locked-85.csv) completed all 96 fills and 96 swaps with 22 paired direct samples. Peak charges were 835,792,896 and 832,499,712 bytes. Both workers reported 822,083,584 locked bytes, zero swap, and successful cleanup.

| Group | A fill (ms) | B fill (ms) | A swap (ms) | B swap (ms) |
| --- | ---: | ---: | ---: | ---: |
| 1 | 35,898 | 35,932 | 151,486 | 151,510 |
| 2 | 108,547 | 108,525 | 139,070 | 139,067 |
| 3 | 123,741 | 123,714 | 136,460 | 136,435 |

The ungrouped times were 2,639 and 9,725 ms. With the same allowance rule, local work receives 197,800 ms. The estimate is 5,318,932 ms and the threefold window plus setup is 16,196,796 ms. The longest individual movement times of 56,596 and 15,095 ms set progress limits of 226,384 and 60,380 ms.

Run 86 used that calibration. After 14 paired direct samples the observer reported direct on A and relay on B. The supervisor requested shutdown. The last full group on both sides ended at operation 96. At operation 114, A reported code 908 (commitment stage, 15,973 ms) and B reported 907 (transfer stage, 16,032 ms). Both were below the 226,384 ms progress limit. A had written 239,778,992 data-channel bytes including framing and handshake. B had read 237,905,792 bytes, leaving 1,873,200 bytes unconfirmed. Neither endpoint reported success. Both temporary environments and forwards were removed. No timing from the interrupted attempt contributes to admission.

[Run 87](m2-locked-87.csv) completed 96 fills and 96 exchanges with 20 paired direct samples. The slowest groups took 128,352 ms and 112,540 ms. The longest single operations took 17,151 ms and 11,349 ms. Ungrouped intervals were 2,641 and 9,110 ms. Allowing 192,880 ms for local work and 240,000 ms for setup gives a total window of 13,542,192 ms.

Run 88 stopped on the seventeenth sample, when B reported a relay while A reported direct. Both peers reported code 1371 at operation 172 during transfer. Elapsed times of 961 and 957 ms were within the 68,604 ms limit. The sender reported 361,589,408 bytes and the receiver reported 361,540,160 bytes. Both exited unsuccessfully and cleanup completed.

### Multiplexer trials

The Linux worker and its Docker supervisor each run in an isolated tmux session. Keep WSL active through the foreground connection, and keep the Windows forwarding process in a separate foreground connection. A tmux session alone did not keep the WSL instance available. Launches 89 and 90 did not qualify. Run 91 completed the short exchange but required separate teardown of the Windows forward. The two private forwards and temporary images were checked and removed.

Run 92 completed eight fills and eight exchanges with 822,083,584 bytes locked and zero swap per endpoint. A sent 5,360 control bytes and 33,655,984 data bytes. B sent 3,824 and 16,829,616 bytes respectively. Peaks were 831,156,224 and 831,205,376 bytes. The worker, container and forward checks passed. Run 93 was excluded because a path observation could not be collected. Subsequent observers stay attached to each endpoint during the attempt. Only an unchanged, matching path class qualifies.

[Run 94](m2-locked-94.csv) completed all three groups on both endpoints. Each observer recorded 31 direct samples. Peak memory was 847,753,216 bytes on A and 832,233,472 bytes on B. Each endpoint reported 822,083,584 locked bytes and zero swap. Both workers, temporary containers, tmux sessions and forwards exited cleanly.

| Group | A fill (ms) | B fill (ms) | A swap (ms) | B swap (ms) |
| --- | ---: | ---: | ---: | ---: |
| 1 | 37,957 | 37,956 | 131,485 | 131,482 |
| 2 | 54,582 | 54,582 | 137,592 | 137,591 |
| 3 | 117,269 | 117,268 | 151,641 | 151,642 |

The ungrouped times of 2,575 and 6,940 ms give 175,520 ms of local allowance. The estimate is 5,222,156 ms. Including setup, the threefold budget reaches 15,906,468 ms. The single-operation maxima of 11,512 and 22,574 ms set progress limits of 46,048 and 90,296 ms.

Run 95 started on the direct path with the run 94 budget. The observers detected a path change. The trial was excluded and both environments were removed. A successful calibration is insufficient to accept the full workload. These records describe the experimental fixture and do not release the full-run entry point on main.

The GCC 13 release executable hashes for runs 80–82 and 83–95 were respectively `b3ec708da813dec3c390964c90876d2c9fb8aa4cf4a21e86a0b936b22935f5a6` and `e5e55ce0468d2978815748a16edc74851c09ca35d17a7b056ce5f408b66a5395`.

## Eight-millisecond data spacing

Experimental release SHA-256 `3009c06b136f3981bdb1ec8bfda72bd0d505995caf83c5113a263675e9d92300` increased the data interval from four to eight milliseconds. Control traffic retained its existing rules. Linux AMD64 duplex-ci-76 audited 347 declarations and passed 456 CBMC checks and 69 witnesses before deployment. Run 103 completed eight fills and eight exchanges. Both endpoints sampled 822,083,584 locked bytes with zero swap.

[Run 104](m2-locked-104.csv) completed 96 fills and 96 exchanges per endpoint. Both observers reported 36 direct samples. Peak usage was 837,341,184 bytes on A and 832,688,128 on B. Each endpoint again sampled 822,083,584 locked bytes and zero swap.

| Group | A fill (ms) | B fill (ms) | A swap (ms) | B swap (ms) |
| --- | ---: | ---: | ---: | ---: |
| 1 | 76,571 | 76,569 | 160,151 | 160,143 |
| 2 | 186,159 | 186,158 | 95,813 | 95,818 |
| 3 | 109,496 | 109,498 | 96,273 | 96,269 |

The ungrouped times of 2,590 and 6,822 ms yield 174,576 ms of local allowance. The estimate is 6,252,108 ms, or 18,996,324 ms after tripling and adding setup. Maximum operation times of 16,500 and 12,806 ms yield progress limits of 66,000 and 51,224 ms.

Run 105 reached at least 96 fills. Each observer recorded 24 direct samples followed by a relay sample. The path change stopped the trial. Both environments and temporary forwards were removed. This excludes run 105 from acceptance. The experiment does not establish whether data spacing affects path stability. Only the evidence is published here.

## Full two-pass guest trial

The matched and formal modes share one writer per direction and the same payload shaping. Run 106 completed the short check with bidirectional Tailscale discovery probes. Run 107 lost observation and was excluded. [Calibration 108](m2-locked-108.csv) completed on the direct path. Run 109 stopped at operation 173 when the path changed. Discovery probes alone did not keep the path stable.

The next build kept 16,384-byte logical frames and capped individual data writes at 4,096 bytes with four milliseconds between permits. Partial writes advance only by the actual count. Control messages keep their own budget. Tailscale probes used the existing pair during direct transfer. Both endpoints checked the connection class every few seconds. No firewall or routing changes were made.

Remote Linux AMD64 batch duplex-ci-79 audited 350 Lean declarations, passed 463 CBMC properties and covered 71 witnesses. The local socket tests and sanitizer controls passed after TSan startup retries. The proofs cover the bounded decisions, arithmetic, chunk progress and schedule. The live transport and kernel observations are runtime evidence.

Runs 110–113 used release SHA-256 `403fca70194fc8ada84929ec354bac6886deab1a7fc4c36728d709b7b156b231`. Run 110 logged all 16 short operations but lacked the final A mapping snapshot and both workers returned failure. The exact cause is unknown. Run 111 passed the short check. [Calibration 112](m2-locked-112.csv) used 96 fills and 96 exchanges. The slowest groups were 93,704 and 135,989 ms. Local allowance was 176,696 ms and setup 240,000 ms. The estimate was 4,564,880 ms and the threefold budget including setup was 13,934,640 ms. The maximum individual observations of 4,249 and 10,273 ms gave stall limits of 30,000 and 41,092 ms. These measured arguments are specific to this attempt. Recalibrate before reuse.

### Run 113

The same two authenticated connections carried 384 fills and two passes of 384 exchanges. Each pass also checked 384 local reads. The [36 progress groups](m2-groups-113.csv) show A reaching cursor 1,537 and B remaining at 1. The final directory and digest scan succeeded on both endpoints. The application payload was 2,304 MiB from A and 1,536 MiB from B. Each transfer adds 128 headers of 48 bytes. Each data stream includes 3,248 warmup bytes. The counters below exclude TLS and network encapsulation.

| Measure | A | B |
|---|---:|---:|
| Control sent (B) | 113,968 | 40,240 |
| Data stream sent (B) | 2,423,000,240 | 1,615,334,576 |
| Cgroup peak (B) | 844,271,616 | 832,864,256 |
| Locked at both snapshots (B) | 822,083,584 | 822,083,584 |
| Mapping swap at both snapshots (B) | 0 | 0 |
| Direct samples | 729 | 780 |
| Wrapper duration (seconds) | 3,472.289 | 3,476.764 |

Both workers returned zero. Each cleared the pool, unlocked it and checked removal. The temporary containers, forwards and tmux sessions were removed. This establishes one complete functional run in the Linux guests under separate 1 GiB limits. Sampling can miss events between observations. It does not prove continuous Windows physical backing, independent per-operation audit, fault recovery or general path stability. The live harness retains its two-hour resident ceiling even when a larger formal budget is admitted.

### Per-operation byte audit

The sender and receiver now take data-lane counter differences around each settled operation. Each direction that moves a block must account for 2,097,152 payload bytes and 6,144 header bytes. A duplicate, gap, wrong direction or wrong count closes the audit cursor. The next valid operation must equal the cursor. The application read cursor is separate. The Lean model proves cursor progression, opposite-end symmetry, replay rejection and exact charges. Remote Linux batch duplex-ci-80 audited 354 declarations. CBMC passed 472 properties and covered 74 witnesses. Each compiler and optimization pair replayed both schedule sizes, including rejection of short, long, skipped and replayed operations. The large schedule was a counter test only.

Run 114 passed the short rehearsal. [Calibration 115](m2-locked-115.csv) preceded run 116, excluded after a path change at operation 592. [Calibration 117](m2-locked-117.csv) used in-tunnel probes and separate path observations. Run 118 stopped at setup and 119 has no verified completion record. Runs 120 and 121 failed before the workload. Run 122 diagnosed forwarding. Subsequent trials used B's WSL loopback listeners as private TCP forwarding targets. Both listeners were verified as local to WSL. No public listener or firewall change was required.

[Calibration 123](m2-locked-123.csv) ran three groups of 32 fills and three groups of 32 exchanges per endpoint. Maximum group times were 85,198 and 86,033 ms. Single operations reached 2,711 and 2,737 ms, so both progress limits were 30,000 ms. With 173,024 ms local allowance and 240,000 ms setup, the estimate was 3,260,192 ms and the threefold window including setup was 10,020,576 ms. A and B observed 304 and 382 direct samples. One A probe did not produce the expected response.

[Run 124](m2-transfers-124.csv) used the same GCC release SHA-256 `1dbaa263e779af63b6b90bf86b20062b6d9052a12a663fbd392d866935b97425`. Both endpoints returned success. All 1,152 operation numbers, block identities and opposite-direction counts matched a separate replay. An empty B block field indicates a one-way fill. Block zero in an exchange is a real block. The 36 progress groups ended at cursors 1,537 and 1. Totals exclude 3,248 warmup bytes per direction, TLS and network encapsulation.

| Measure | A | B |
|---|---:|---:|
| Settled data sent (B) | 2,422,996,992 | 1,615,331,328 |
| Settled data received (B) | 1,615,331,328 | 2,422,996,992 |
| Control sent including warmup (B) | 113,968 | 40,240 |
| Peak cgroup usage (B) | 843,673,600 | 833,351,680 |
| Duration (seconds) | 3,088.112 | 3,092.686 |
| Direct path observations | 1,823 | 2,295 |
| Probe intervals without expected TSMP reply | 14 | 0 |

Each endpoint reported 822,083,584 locked bytes and zero mapping swap at both snapshots. Both temporary environments and forwarding sessions were removed. The observed byte difference was zero. This evidence covers the guest workload and application counters. It cannot establish uninterrupted Windows physical residency, detect every path transition between samples or establish recovery after an arbitrary failure.

### Dependency checks at sealed directories

Use the separate `dependency` mode with a fresh matched calibration. Stop after initial fill and one exchange pass. For each of those two barriers both workers scan their stable slots against the expected digests before A samples a new index. A verifies an unrelated local block before requesting a B block. A must find no local directory entry for the target. B must find exactly one. A checks the metadata digest against its manifest and polls for unexpected payload. The data counter must remain unchanged until release. The same selected operation then returns a verified block to scratch using a separate read attempt. A accepts it once, clears scratch and leaves the stable directory intact.

The two-hour budget includes setup and three times the sum of 12 fill groups, 12 exchange groups, the local allowance and 60 seconds for two reads. Reserve 30 seconds for cleanup. [Calibration 125](m2-locked-125.csv) measured maxima of 85,151 and 85,879 ms per group and 2,706 and 2,757 ms per operation. With 172,032 ms of local allowance and 240,000 ms for setup the budget was 7,093,176 ms. Both reads had 30-second limits.

Run 126 used GCC release SHA-256 `68bd4c5d656ac9cdee60f83879dd580fd0e94a06b1c0f7fd63c47dadad1c1b58` from duplex-ci-82. The batch audited 359 Lean declarations and passed 499 CBMC checks with 78 witnesses. Both workers reported these identical results.

| Barrier | Operation | Block | Version | Withheld payload received (B) | Released payload (B) | Accepted reads |
|---|---:|---:|---:|---:|---:|---:|
| After fill | 452 | 720 | 1 | 0 | 2,097,152 | 1 |
| After first exchange pass | 904 | 180 | 2 | 0 | 2,097,152 | 1 |

All 768 regular transfer records and 24 groups matched on both endpoints. A sent 101,744 control bytes and 1,615,334,576 data bytes. B sent 28,048 and 811,875,504 respectively. Both endpoints reported 822,083,584 locked bytes and zero mapping swap at both snapshots. Peaks were 844,103,680 and 833,024,000 bytes. Durations were 2,062.175 and 2,066.443 seconds. All 1,215 A and 1,532 B path observations were direct. A had nine probe intervals without the expected TSMP reply. Cleanup succeeded.

The formal checks cover selection, version, acceptance rules, time bounds and byte arithmetic. The in-process checker and counter observations test withholding at runtime. This trial keeps B alive and does not establish recovery after loss of its only copy.

### M3 frame layout and matched routes

Batch duplex-ci-84 checked both fixed pool widths offline. At 1,536 slots the initial fill and two exchange passes use 4,608 operations with 7,680 distinct directed transfers. The planned payload is 16,106,127,360 bytes plus 47,185,920 bytes of chunk headers. These counts exclude control and transport overhead. The fixture enumerated every 16 KiB span, rejected a one-bit change in each of its twelve header fields and checked that each matched fill names the block returned by the corresponding first exchange. The pool width is a local configuration parameter. Both ends must use the same profile.

B audited 372 Lean declarations. A passed 517 CBMC checks, all 80 coverage goals, GCC and Clang debug and release tests and the sanitizer controls. The thread control detected the injected race after startup layout retries. These are offline checks. No M3 payload traversed the network in this batch.

### M3 paired calibration with 4 KiB writes spaced four milliseconds apart

The `large8` and `large96` modes use the same 1,536-slot layout as the large replay. Each side pre-touches four adjacent ranges before locking the continuous mapping. The two mapping checks surround the entire calibration. The scratch slot starts at byte 3,221,225,472. Control counts at the end include one final 16-byte completion signal per endpoint after the inner calibration check.

Linux AMD64 duplex-ci-86 audited 387 declarations, passed 522 CBMC checks and covered 82 witnesses. All four builds passed. The thread control detected the injected race after startup retries. Guest-ci-26 verified the shared mapping check in both offline profiles and the 16 MiB diagnostic. The following paired runs used release SHA-256 `8e633e8565c3105d1e2620fcc8c4f7c23b89b7a1104386444eeb93fe15d1eca9` with separate 4 GiB cgroups, zero swap allowance, mutual TLS and one pair in flight.

| Run | Pairs | Peak A (B) | Peak B (B) | Control A / B (B) | Data A / B (B) | Direct samples A / B |
| --- | ---: | ---: | ---: | --- | --- | --- |
| [127](m3-locked-127.csv) | 8 | 3303710720 | 3302936576 | 5360 / 3824 | 33655984 / 16829616 | 27 / 32 |
| [128](m3-locked-128.csv) | 96 | 3315429376 | 3303297024 | 27888 / 9456 | 403836080 / 201919664 | 308 / 383 |

Both endpoints reported 3,288,334,336 bytes resident and locked with zero sampled swap at both barriers, completed cleanup and removed the temporary forwards. A missed one probe in run 128. No successful observation reported a relay. These runs sampled the guest mapping and exercised a subset of the logical object.

Run 128 took at most 85,197 ms per 32 fills and 86,363 ms per 32 exchanges. Single operations reached 2,729 and 2,949 ms. The larger ungrouped interval was 9,395 ms. Scaling that by 32 and adding 120,000 ms gives a conservative local allowance of 420,640 ms. The threefold window for 48 fill groups and 96 exchange groups including 240,000 ms setup is 38,642,832 ms. This projection applies only to this pacing profile.

### M3 calibration with the standard application rate limiter

The `native8` and `native96` modes keep the large layout, deadlines and transfer checks. Both use the common rate limiter without the additional four-millisecond delay. The limiter admits at most one control request of up to 1,024 bytes and one data request of up to 16,384 bytes per monotonic millisecond. Across 1,001 ticks this bounds admitted application bytes per sender at 17,425,408. This count excludes external transport overhead.

Batch duplex-ci-87 audited 393 declarations, passed 528 CBMC checks, covered 84 goals and passed four Linux AMD64 builds and sanitizer controls. The thread control detected the injected race after startup retries. Release SHA-256 was `63e93081160144f1d9161628a320fb7aea88a2f3fe3c2a3d183c81e0775c0122`.

| Run | Pairs | Peak A (B) | Peak B (B) | Control A / B (B) | Data A / B (B) | Direct samples A / B |
| --- | ---: | ---: | ---: | --- | --- | --- |
| [129](m3-locked-129.csv) | 8 | 3303403520 | 3303227392 | 5360 / 3824 | 33655984 / 16829616 | 6 / 8 |
| [130](m3-locked-130.csv) | 96 | 3304296448 | 3303096320 | 27888 / 9456 | 403836080 / 201919664 | 76 / 91 |

A missed two probes during run 130. All classified samples were direct. Both endpoints passed mutual TLS checks, showed 3,288,334,336 bytes resident and locked and zero sampled swap at both barriers, and finished cleanup. Run 130 took at most 19,581 ms per 32 fills and 29,854 ms per 32 exchanges. The longest individual operations took 810 and 1,070 ms. The ungrouped intervals were 4,855 and 9,051 ms. Using the same allowance rule as run 128 gives 409,632 ms for local work and a total projected window of 12,886,512 ms including setup and the threefold margin. A complete run still needs a fresh calibration with the final build.

### M3 resident sequence

Linux AMD64 batch duplex-ci-89 audited 403 Lean declarations, passed 542 CBMC checks and covered 85 goals. Both endpoints in the offline socket-pair test completed 4,608 operations with four resident transitions each. The last ticket was 18,433 and the final phase was idle. A separate run replayed the reservation for operation 1,537 at operation 3,073. Both endpoints observed the resident close its reply pipe without acknowledging the replay. GCC and Clang passed both configurations. The independent route replay checked both widths, including the 6,145 terminal cursor for M3. No remote payloads were used for this sequence test.

### M3 full-size runner and interrupted trials

The `large-formal` mode accepts the same six positive integer measurements as `formal`. For 1,536 slots it reserves 30,000 ms for teardown and rejects a window above 18,000,000 ms including setup. The C test checks the exact limit and one millisecond past it. The data and control counters cover 64-bit totals. A complete trial requires 4,608 transfers in order, 144 groups, A's final read cursor of 6,145, consistent final directories and digest checks at both workers. Each sender must account for every directed transfer. The payloads including frame headers and warmup should total 9,691,991,216 bytes from A and 6,461,328,560 from B on the data lane. The corresponding control totals including the last signal are 445,744 and 150,832 bytes. The timing and rate properties apply to application admission. The harness checks the Linux guest mapping at two barriers. It cannot certify continuous physical residency on the Windows hosts.

The initial run used duplex-ci-92. Its [calibration 131](m3-locked-131.csv) projected 14,971,680 ms. Run 132 stopped when B observed a relay after 60 direct samples. Calibration 133 also stopped on a path change. Neither trial qualified.

The revised runner uses `even8` or `even96` for calibration and the same window limiter for `large-formal`. Each data admission requests at most 8,192 bytes and the next is eligible two monotonic millisecond ticks later. Control retains its own limit. The older `native96` and `large96` modes have different pacing and are unsuitable for this build's full run. The CBMC timeout increased from 75 to 120 seconds after a solver timeout. Batch duplex-ci-95 audited 418 Lean declarations, verified all 600 CBMC properties, covered 89 witnesses and passed GCC and Clang in debug and release configurations. The thread control detected the injected race after startup retries. The release SHA-256 was `4cf90e125e12d984601126129f3618ec7d0d558544c01ed14bb5b91ff98a12d4`.

[Trial 134](m3-locked-134.csv) passed eight pairs. Attempts 135 through 137 did not reach a paired calibration. From run 138 onward each host built its own ephemeral runtime layer from its verified local libraries. The worker executable remained identical. [Trial 138](m3-locked-138.csv) passed eight pairs with the new layers. Both subsequent 96-pair calibrations completed with 3,288,334,336 bytes locked on each side, zero sampled swap, 27,888 and 9,456 control bytes sent and 403,836,080 and 201,919,664 data bytes sent by A and B respectively.

| Calibration | Slowest 32 fills / swaps (ms) | Local allowance (ms) | Total budget (ms) | Direct samples A / B | Follow-up |
| --- | --- | ---: | ---: | --- | --- |
| [139](m3-locked-139.csv) | 27726 / 34317 | 404416 | 15329088 | 111 / 138 | 140 stopped on A's switch to relay |
| [141](m3-locked-141.csv) | 27536 / 34307 | 395680 | 15272640 | 112 / 135 | 142 stopped on relay observations at both ends |

The observer sampled peer status around TSMP probes for run 139 and used [DISCO probes](https://tailscale.com/docs/reference/ping-types) with status checks for run 141. A missed one probe in run 139. The full attempts were torn down after path changes. No mixed-path result counts toward acceptance. Full distributed completion remains open.

### M3 repeat calibration after path changes

Both reruns used the same duplex-ci-95 executable, host-local runtime layers and the two-millisecond pacing profile. Each completed 96 fills and 96 exchanges with the expected application bytes, two matching locked mapping checks and zero sampled swap on each side. The observer used TSMP and status checks.

| Calibration | Slowest 32 fills / swaps (ms) | Local allowance (ms) | Total budget (ms) | Direct samples A / B | Missed probes A / B |
| --- | --- | ---: | ---: | --- | --- |
| [143](m3-locked-143.csv) | 65854 / 85869 | 409344 | 35681280 | 178 / 223 | 10 / 4 |
| [144](m3-locked-144.csv) | 28542 / 36114 | 395616 | 15937728 | 114 / 136 | 1 / 0 |

The first result exceeded the five-hour cap and stopped at admission. The second fit, but the following attempt stopped before the private transport opened. Neither contributes a completed full-size run. Both endpoints removed their temporary containers.

### Bounded receiver acknowledgements

The [146 calibration](m3-locked-146.csv) on duplex-ci-95 passed with a 15,335,712 ms projection. The next trial stopped after B observed a switch from direct to relay. Both temporary environments closed. No earlier pass was combined with this partial run.

The opt-in `credit8`, `credit96` and `credit-formal` modes admit up to 4 KiB per application data write. A receiver sends a 16-byte control acknowledgement every 256 KiB of payload. The sender waits before advancing. The generation, directed transfer number, sender and segment tag must all match. The final acknowledgement follows digest verification. None of these acknowledgements commits the directory. The exchange still requires the two-sided decision. The additional control budget per endpoint for a full trial is 393,216 bytes on A and 589,824 on B.

Linux AMD64 batch duplex-ci-97 audited 425 declarations, passed 615 CBMC properties and covered 92 goals. Four builds exercised all 61,440 tags and rejected the adjacent byte offsets. Sanitizer controls passed after thread runtime layout retries. Release SHA-256 was `dda9aa805655eb58331ae73b1bf84d81e7f9d1b45b82763ddb4390291f8911ed`.

[Run 148](m3-locked-148.csv) completed eight pairs and [run 149](m3-locked-149.csv) completed 96. Both hosts reported 3,288,334,336 bytes resident and locked and zero sampled swap at both barriers. In run 149, A and B sent 40,176 and 34,032 control bytes and 403,836,080 and 201,919,664 data bytes respectively. The 303 classified observations were direct, with two missed probes on A. Peak charges were 3,313,012,736 and 3,303,198,720 bytes. Both containers and temporary forwarding were removed. The slowest groups took 34,216 and 42,054 ms. With 406,368 ms local allowance and 240,000 ms setup, the 18,497,760 ms projection exceeded the five-hour cap. Admission stopped before full allocation.

### Full 6 GiB guest trial with 512 KiB acknowledgements

Modes `half8`, `half96` and `half-formal` use four receiver acknowledgements per directed 2 MiB block. Their tags are disjoint from the 256 KiB profile. The 4 KiB data request ceiling, digest checks, directory transitions, two private TLS channels and five-hour full-run ceiling are unchanged. Each endpoint prepares its own temporary runtime layer. Both ran release SHA-256 `1f43f658663e1f7b38b5528ac4341e9b7c7735a44b52876addbb100c5bfe984f`.

Remote Linux AMD64 batch duplex-ci-99 audited 430 declarations, passed 618 CBMC properties and covered 94 goals. GCC and Clang passed debug and release tests and the sanitizer controls. The thread control detected the injected race after a startup layout retry.

[Run 150](m3-locked-150.csv) exercised eight pairs. [Run 151](m3-locked-151.csv) exercised three groups of 32 fills and three of 32 exchanges. Group maxima were 28,043 and 37,327 ms. The single-operation maxima of 1,136 and 1,383 ms gave 30,000 ms stall limits. The larger ungrouped time of 8,496 ms gave 391,872 ms local allowance. The threefold budget including 240,000 ms setup was 16,203,984 ms. A and B recorded 115 and 145 direct samples, with two missed probes on A.

[Run 152](m3-transfers-152.csv) completed the initial 1,536 fills and both 1,536-pair passes. A generated 3,072 high-entropy blocks and retained the digest pairs for both versions. Each stable set held 3,221,225,472 bytes. All 4,608 paired log records matched the prescribed block numbers and per-operation byte counts. A completed 6,144 reads with terminal cursor 6,145. The directory and content scans passed at each barrier. The 144 progress groups ended at operation 4,608 on both sides.

| Guest measurement | A | B |
| --- | ---: | ---: |
| Execution interval (s) | 5768.867 | 5773.084 |
| Locked and resident at each mapping check (B) | 3288334336 | 3288334336 |
| Peak cgroup charge (B) | 3316584448 | 3304534016 |
| Sampled swap (B) | 0 | 0 |
| Payload sent (B) | 9663676416 | 6442450944 |
| Framed data sent before warmup accounting (B) | 9691987968 | 6461325312 |
| Data sent including warmup (B) | 9691991216 | 6461328560 |
| Control sent including settlement (B) | 642352 | 445744 |
| Direct observations | 3236 | 4076 |
| Missed probes | 100 | 44 |

The endpoints exchanged 15 GiB of payload. The application data counters also include 128 headers of 48 bytes per directed block and 3,248 warmup bytes per endpoint. All classified samples were direct. A missed probe does not establish the path during that interval. Both processes returned success after the wipe, unlock and unmap checks. The temporary engines or containers and forwarding were cleaned up. This is a functional guest result. The snapshots cannot establish continuous Windows physical residency. The independent failure, recovery and adaptive-granularity trials remain separate.

### Independent 6 GiB dependency trial

The `half-dependency` mode uses the same mapping and half-MiB receiver bounds as `half-formal`. The test stops after initial fill and the first exchange pass. Each barrier seals both directories before the verifier draws a target from B's exclusive set. A checks an independent local block. B reports the requested length and digest while withholding the content. The data counters must stay unchanged and A must find no pending payload. Release reuses the selected operation under read attempt 4, with acknowledgement tags disjoint from the original exchange. Full receipt and digest verification are required before a single successful completion. A second completion is rejected and the scratch slot is wiped.

Linux AMD64 duplex-ci-101 audited 437 Lean declarations, passed 625 CBMC checks, covered 97 goals and passed the four build configurations and sanitizer controls. The thread control detected the injected race after startup retries. The release SHA-256 was `2862986b63447171e8bcb0f02416c69f2e14676eb5898362f852b8e9b065adb1`.

Following [calibration 153](m3-locked-153.csv), run 154 stopped on a relay observation at B. [Calibration 155](m3-locked-155.csv) measured group maxima of 27,797 and 37,906 ms. With 355,136 ms for local work, two 30-second checks, a threefold margin and 240,000 ms setup, the independent window was 10,946,640 ms.

Both logs from run 156 matched on all 3,072 normal operations, 96 groups and these two separate reads.

| Sealed directory | Operation | Block | Version | Payload while held (B) | Payload after release (B) | Completions |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Initial fill | 3034 | 2878 | 1 | 0 | 2097152 | 1 |
| First exchange pass | 3844 | 792 | 2 | 0 | 2097152 | 1 |

A and B sent 495,088 and 298,384 control bytes and 6,461,328,560 and 3,234,872,496 data bytes including warmup and headers. Each endpoint reported 3,288,334,336 bytes resident and locked at both checks and zero sampled swap. Peaks were 3,308,199,936 and 3,304,714,240 bytes. Local intervals were 4,482.792 and 4,485.878 seconds. The observers recorded 2,439 and 3,051 direct samples with 95 and 57 missed probes. Both workers exited successfully and the temporary environments were removed. This trial tests withholding and release while the provider remains available. Loss of the sole provider requires a separate trial.

### Sole provider exit after the initial fill

Run 157 stopped during calibration when B observed a relay. [Calibration 158](m3-locked-158.csv) used the same GCC release binary as run 159, SHA-256 `bf895939e6a6ef94b4702f9c39ebe3bfce456479521f64978d05bd51560e8cdf`. The 28,227 and 38,221 ms maxima, 383,136 ms local estimate and 240,000 ms setup gave a conservative 11,137,920 ms window using the dependency budget, including an unused exchange pass.

In `half-loss`, both endpoints rejected a 3,072-block two-copy request before filling. They then ran a separate single-copy fill. Both logs matched across 48 groups and 1,536 transfers. Each worker validated the sealed directory and payloads. B wiped, unlocked and unmapped the pool before exiting. Its parent waited for a successful child exit and sent a generation-bound 16-byte control notice through the same authenticated connection. A reported terminal loss of V blocks [1536,3072), version 1, exactly 3,221,225,472 bytes. No replacement reads or retries followed. Success here means the test observed the required application failure. A transport interruption alone cannot establish that the provider exited.

| Endpoint | Worker control B | Worker data B | Peak B | Elapsed s | Direct samples | Missed probes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 347360 | 3230665904 | 3317202944 | 3358.979 | 1747 | 73 |
| B | 150752 | 3248 | 3303362560 | 3361.738 | 2092 | 92 |

B sent 150,768 control bytes including the parent notice. Both mapping checks on each side reported 3,288,334,336 resident and locked bytes with zero sampled swap. Both environments and the temporary listener were removed. These guest checks do not establish continuous physical backing on Windows.

### Transfer size decisions

The R10 experiment starts at level 2. Levels 1–4 select 4 KiB, 64 KiB, 256 KiB and 2 MiB. Each call to `cf_grain_step` consumes a complete 256-request window for one region. Keep the input record, including wait time, estimated round trips saved and actual trips. The caller supplies distinct useful bytes within the fetched ranges, extra bytes and the permitted overhead. A zero level rejects the sample.

Two successive windows with at least 75% use permit one step up if the current estimate saves a round trip. Below 25% use or above budget the choice drops one level where possible. Pressure disables prefetch and promotion. Outstanding loans or cancellation freeze the level and return backpressure. A change, cancellation, pressure or outstanding loan clears the previous hot window. The decision does not itself move any pages or establish a performance advantage.

### Subpage directory accounting

At 4 KiB per page the 6 GiB object has 1,572,864 logical indices. One 32-byte entry and one separate 32-byte digest per index consume 100,663,296 bytes before allocator overhead. The remaining control allowance is 33,554,432 bytes per endpoint. Position encodes the endpoint and physical page. Divide its endpoint-relative index by 512 for the slot, then multiply the remainder by 4,096 for its byte offset.

`cf_page_exchange` proposes two directory rows for a single ordered publisher. A reservation blocks new loans. Both rows must have drained, name the same active policy and pending ticket, and pass verification before changing position. Their next generation exceeds both previous generations. Logical versions, dirty flags and digest indices stay with the logical data. Cancellation leaves both reservations for explicit settlement. The test covers the directory transition only. Data integrity, policy validation and settlement must be established by the caller.

### Four MiB content replay

The fixture stores two full 512-page halves in one process with an independent byte oracle. Each fixed level and the adaptive policy replay 256 forward requests, 256 reverse requests and 256 strided single-byte requests. Every window includes a cancelled proposal and an adjacent edit. Each moved pair and each requested page and its neighbors are compared, followed by a full scan per window. Only first use of newly imported data contributes to the useful-byte count. The adaptive levels after the windows are 2, 3 and 2. The saved-trip estimate halves the number of scan trips and assumes no saving for strided accesses.

The golden rows give the selected policy (zero for adaptive), final level, exchanged page pairs and issued tickets. These are local correctness counts. The fixture has no transport or host residency evidence and supplies no latency measurements.

### Guest and host observations in run 162

The [short replay](m3-locked-162.csv) used the same release binary as run 159. Both workers completed eight fills and eight exchanges. The two mapping checks per worker showed 3,288,334,336 resident and locked bytes and zero sampled swap. Peaks were 3,303,837,696 bytes on A and 3,302,559,744 bytes on B. All 24 successful path samples were direct with no missed probes.

Each host had no running WSL VM before observation. A temporary Windows Hyper-V VID trace on each host captured one version-zero event 5095 during the startup interval. Both events reported PinBackingPages equal to zero. Only aggregate counts and pin flags were retained. This temporal correlation does not bind a partition identifier to the worker or track individual pages. The guest results cannot establish physical pinning or rule out host paging. There is no positive observation of a page-out here. Both temporary traces, files and listeners were removed.

### Isolated host configuration control

On each host in turn, a temporary 512 MiB, single-vCPU HCS Linux VM reached Running with no network, data disk or GPU. The HCS configuration requested PinBackingPages and termination on last handle close. Both traces had exactly one version-zero VID 5095 with twelve fields. The partition identifier matched the current HCS runtime identifier on each host. Both pin flags were one. Neither VM remained in the host inventory after shutdown. Both traces and their temporary files were removed.

The [HCS memory schema](https://learn.microsoft.com/en-us/virtualization/api/hcs/schemareference#virtualmachine_memory) describes pinning on first access. This small configuration control supplies no page history for the 3,136 MiB worker mappings. The evidence check accepts the configuration separately and credits zero worker bytes for both controls. A synthetic complete record exercises the positive branch. Its inputs require independently validated per-generation coverage with continuous tracking and no unauthorized backing. The predicate cannot collect or authenticate those inputs.

### Two pinned guests with page scans

The first host-to-guest socket test (173) failed before the virtual socket device was configured. Run 174 passed with the device. [Run 175](m3-locked-175.csv) exchanged data over two mutually authenticated TLS channels. The guests used local Hyper-V sockets without network adapters. Each host forwarded ciphertext. The TLS keys stayed inside the two disposable containers.

[Run 176](m3-locked-176.csv) added four full scans per endpoint. [Calibration 177](m3-locked-177.csv) completed eight per endpoint. Run 178 used the same release SHA-256 `6dc1c34a61683756c28334e241f320219a4febd5ee983dba01365b3546f5f0fe`. The slowest fill and exchange groups took 24,730 and 32,766 ms. Local allowance was 735,968 ms. Including a threefold margin and 240,000 ms setup, the budget was 15,445,632 ms.

The 4,608 paired rows in run 178 exactly matched the [existing transfer table](m3-transfers-152.csv), including both directions and block order. A completed 6,144 reads. Useful traffic was 9 GiB from A and 6 GiB from B. The following counters include framing and warmup at the application streams, excluding TLS and tunnel overhead.

| Worker | Control bytes sent | Data bytes sent | Parent peak bytes | Seconds | Direct samples | Miss records |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 642352 | 9691991216 | 3300651008 | 4554.961 | 3831 | 318 |
| B | 445744 | 6461328560 | 3300622336 | 4567.245 | 4388 | 4 |

Each endpoint performed 146 complete scans of 802,816 pages, from initial lock through every 32 transfers to the final wipe before unlock. Each scan read 1,568 batches of 512 entries from [Linux pagemap](https://docs.kernel.org/admin-guide/mm/pagemap.html). The high byte had to indicate present, exclusively mapped anonymous memory without swap, guard or userfaultfd flags. No frame numbers or addresses were logged. Both smaps checks reported 3,288,334,336 resident and locked bytes with zero swap. Each host matched a single pin-enabled VID 5095 to the worker VM and confirmed removal. These discrete scans do not resolve intervening remaps or prove a continuous per-page backing history. No path changes were observed. Miss records count diagnostic lines and can include multiple lines from one probe.

### Live local withdrawal

The two modes share the [offline receiver](m2-guest.md) and release clock. Both first reject a two-copy request before filling the pool. A half-rewrite changes 1 MiB of U block zero without committing. Its digest must differ from both complete versions. In the B trial the exchange pass first settles all 1,536 updated U blocks on B. The receiver on the selected side requests 3 GiB locally. Only an unmapped, unlocked and erased old pool permits the new write. Peer confirmation follows local verification. Both peers terminate the application with loss of U [0,1536), retaining the last confirmed version in the report. No remote confirmation is needed to reclaim locally.

[Calibration 179](m3-locked-179.csv) had complete application counters but an unexpected TLS EOF on A. Run 180 wrote 3 GiB in 2,300,254,159 ns. We repeated the A case with explicit client shutdown and successful exit checks on both OpenSSL processes per endpoint. [Short replay 181](m3-locked-181.csv) passed that check. [Calibration 182](m3-locked-182.csv) and [calibration 184](m3-locked-184.csv) gave independent conservative budgets of 10,495,968 and 10,246,944 ms for runs 183 and 185. All used SHA-256 `38e18d92bafbaa65b3f6afe0f739ce8442af4b3bf6d7043cdb93cbb24410339f`.

| Run | Requester | Last version | Transfers | Last access ns | Wipe ns | Unlock ns | Unmap ns | Written ns | Verified ns |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 183 | A | 1 | 1536 | 6038 | 1626455648 | 1653715736 | 1702172178 | 2300546427 | 3026465241 |
| 185 | B | 2 | 3072 | 23900 | 1519288200 | 1545053900 | 1589441900 | 2133408500 | 2781232200 |

Each time is relative to the request. The local process verified all 3,221,225,472 bytes in each trial. Each endpoint passed 50 page scans in run 183 and 98 in run 185. Both trials reconciled the entire operation prefix and completed explicit TLS shutdown. Both VMs in each pair reported matching pin policies and were removed. These tests exercise a local request during paired work. Windows host reuse, CLI dispatch and automatic pressure sensing are separate measurements.

### Integrity matrix in run 186

The two workers produced identical [quarantine records](m3-integrity-186.csv) for operations 1537–1616. The release SHA-256 was `302230e9a4fc75c8c46cb343954e57c4229721a3b5495b5f9d50f50f89e06be3`. Each case used one 2 MiB candidate within the locked mapping. The columns use zero-based codes.

| Dimension | 0 | 1 | 2 | 3 | 4 |
| --- | --- | --- | --- | --- | --- |
| Phase | Source read | Receipt | Before switch | Resident check | |
| Fault | One bit | Wrong page | Old version | Wrong directory ID | Middle page removed |
| Source | Verified copy | Absent | Revoked | Corrupt | |

The detector rejected every injected candidate. The fixture does not expose rejected bytes to an application. Its zero field records the rejection branch, not a separate application byte counter. A directory mismatch stopped the case even with a good copy. Only 16 cases qualified for retransmission. Each used a distinct attempt and a fresh receive slot with another digest check. The other 64 stopped without retransmission. Each case wiped and checked the candidate, backup and receive slots.

The 60 initial transfers and 16 repairs accounted for 159,853,744 data-stream bytes from A including warmup and headers. B sent 3,248. Control counts were 12,560 and 9,744. Both TLS channels shut down cleanly. Each VM had one matching pin event and was removed. The phase markers exercise the verification rule on real transferred data. They do not independently exercise a production directory commit or time-based background scrub.

### R12 view and scrub checks

The integrity fixture reserves a fourth 2 MiB slot as the consumer view. The detector rechecks the candidate at each simulated transition. For the resident phase it samples the monotonic clock before corruption and waits at least 100 ms before checking again. Each failed attempt enters stage 5 and must deny a second request even with a positive verification flag. A repair starts from stage zero in a separate slot. B hashes the copied view and checks that another delivery from the completed stage is denied.

Each `view` row lists operation, original local stage (zero on the passive end), rejected bytes copied, verified repair bytes copied and resident interval in ns. Both ends clear the view after each case. This measures a single scheduled check per resident fault within the fixture. Continuous background checks and the full directory lifecycle require separate trials.

### R10 fixed request lists

For the 4 MiB fixture, Lean and each C build emit 1,280 requests per trace, five windows of 256. The runner compares SHA-256 across all four builds and Lean. Each row holds trace ID, sequence, byte offset, byte count and write flag.

IDs 0 and 1 scan whole pages in ascending and descending order. ID 2 samples single bytes using a deterministic polynomial permutation modulo 2²². ID 3 puts 1,152 requests in the first 419,430 bytes. ID 4 edits both sides of a page boundary. ID 5 contains 896 reads and 384 writes. ID 6 moves the hot region by 2 MiB halfway through. ID 7 issues writes for use with an initially dirty, full fixture. The list check covers request generation only. It provides no network or latency measurements.

### R10 reference content replay

Each build replays the eight input lists against four fixed widths and the adaptive policy. Each trace resets a full pair of 2 MiB halves, with all pages dirty for trace 7. Requests spanning pages complete in fragments. The reference fixture checks content and versions on each exchange, checks the requested page and neighbors after each fragment, cancels a pending exchange and checks all 1,024 pages after each window.

The 200 deterministic rows per build report policy, trace, window, current and next levels, application read and write bytes, imported bytes, unique imported bytes touched, trips and estimated saved trips. Each imported byte counts at most once per import within a window. Each import exchanges the same number of bytes in the other direction. The reference arrays and usage bitmap belong to the test harness. This run measures simulated page movements in one process. The paired worker trial must measure network overhead and latency separately.

### R10 paired replay

The duplex test modes `pages1` through `pages4` select the fixed levels. `pages5` selects adaptive replay. Each peer keeps a live 2 MiB half, two 2 MiB scratch buffers, and a separate synthetic oracle inside the locked arena. Only transferred bytes populate a new live slot. Each side checks the proposed contents against its oracle, exchanges a verification signal, and then updates its own mapping. Any discrepancy aborts the fixture. The signals exercise the success path without claiming distributed crash recovery.

Each paired row follows the reference window fields, then gives nearest-rank p50, p95 and p99 in ns from 256 local samples. Use A for requester latency. Samples include checks and protocol waits. Each trip sends the indicated payload and a 16-byte frame header in each direction, plus one 16-byte control signal per side. These counters exclude TLS and tunnel overhead. The fixture targets protocol behavior at 4 MiB, independent of the full 6 GiB trial.

### Local response during paired transfers

Modes `touch-a` and `touch-b` exercise one receiver at a time. A local thread writes and then verifies a single byte per 4 KiB page across a separate 16 MiB region of the locked arena. The timer covers the writes only. Both conditions use the same thread setup. The quiet sample runs before requesting data. The loaded sample must start after receipt of the first 4 KiB and finish before the remaining bytes of the 2 MiB transfer have arrived. The receiver checks all payload bytes. One warmup pair precedes 100 alternating pairs. Each row records the sample number, quiet time, loaded time and receive interval in ns. The summary reports both 95th order statistics, both maxima and whether the increase fits the larger of 5 ms and 10% of quiet p95.

A timing failure invalidates the run. An observed threshold miss is retained as a result. These samples measure the selected operation inside the guest, without measuring desktop interaction or memory reuse by the host.

### Dedicated guest return control

The offline `--host-return` mode checks the exact 3,136 MiB locked mapping and scans its 802,816 pages. It waits for a single release byte (ASCII R) on standard input. It acknowledges the stop, clears the region, checks a byte per page, unlocks and verifies removal. EOF or an unexpected byte fails the trial after cleanup.

For the separate host observation, compare the specific guest working set and available host RAM against their pre-request values. Require three consecutive samples showing at least 3 GiB returned by both measures before testing local writes. An exit qualifies only for the disposable guest. Host memory availability alone cannot identify original physical pages.
