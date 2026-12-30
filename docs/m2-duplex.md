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
