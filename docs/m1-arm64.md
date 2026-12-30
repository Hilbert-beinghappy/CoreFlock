# M1 native Linux ARM64 validation

Batch `arm-02` ran on Apple silicon in Docker Desktop (Linux arm64 engine 28.5.2). GCC 13.3.0 and Clang 18.1.3 each built all six C17 kernels with debug and release flags. All four libraries passed the ABI probe, ELF checks and ten-symbol export check. The controls detected an extra export, a mixed AMD64 object and intentionally incompatible declarations.

All 36 native executions matched the expected output byte for byte with empty stderr. Each execution also rejected five malformed inputs with exit code 2 and no stdout. The nine suites cover ledger, range, lease, bytes, cell, use, fragmentation, lifetime and capacity. Each configuration covers 578 trace rows. The Lean, WP, CBMC and sanitizer evidence remains in the [AMD64 report](m1-amd64.md). This run checks the corresponding C sources and fixtures on ARM64. It does not exercise network interoperability.

## Reproduction

Use a native ARM64 Mac with Docker Desktop, GNU timeout and the desktop-linux context. Verify the signed SHA256SUMS for Ubuntu Base 24.04.5 arm64 at the [Ubuntu Base archive](https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/). The compressed rootfs SHA-256 is `a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2`. Import the tarball with `docker import --platform linux/arm64 ubuntu-base-24.04.5-base-arm64.tar.gz coreflock-verify:noble-24.04.5-arm64`. The runner checks the uncompressed layer digest.

Populate `.local/arm64/noble/` with the 52 [pinned packages](../verification/arm64/packages.sha256), preserving their pool paths relative to https://ports.ubuntu.com/ubuntu-ports/. Keep a verified cache because package versions may rotate. Run `bash tools/verification/arm64 NEW_BATCH_ID` from the repository root. The container rechecks package and input hashes before using a temporary sysroot. It runs without network, host mounts or privileges. Logs stay under `.local/verification/NEW_BATCH_ID/`.

The input manifest SHA-256 was `b6ae64d3258a6627618dd6cf1716e270c3e3bc891a4f8cad9bb6ac44814deefb`. The log SHA-256 was `c4dfdb7e9c845bbfd025ac4686ff511b2086680d2888156fbe3b3d736a956eca`. The log records outputs and build hashes. Use the input manifest to distinguish changes to validation logic.
