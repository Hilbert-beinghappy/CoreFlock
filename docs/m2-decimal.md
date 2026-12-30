# Decimal bytes and identifiers

CLI counts and identifiers use canonical unsigned decimal strings. Start a field at value zero and state zero. Feed each unescaped ASCII byte in order. Accept the field only when the closing delimiter follows state one. An empty field is incomplete. A second digit after an initial zero, a sign, whitespace, punctuation, any non-ASCII byte or overflow latches state two and clears the value. Once latched, consume the rest of the field without accepting a suffix. No floating-point conversions or locale-dependent classifications are involved.

The two-word accumulator belongs to one field. The caller supplies delimiters, a bounded frame and a fresh initial state for each field. No arbitrary client-supplied accumulator may be resumed.

## Verification scope

The C17 kernel accepts a 16-byte accumulator and one unsigned code by value. Its two return paths make no stores or calls. It checks the prefix and final digit before multiplying by ten. The mathematical contract evaluates the result with unbounded integers. The Lean append theorem covers field splits across reads and the terminal theorem rules out restarting on a suffix.

Linux AMD64 batch `decimal-ci-01` audited eight Lean declarations and compared 26 reference cases. Frama-C WP proved 112 obligations. CBMC checked eleven properties and six witnesses over two consecutive calls, with unwind bound five. Five mutations covering zero prefixes, invalid states, non-digits, the maximum and overflow were rejected. Both compilers passed debug, release and ABI checks. The four runtime controls passed with two TSan startup conflicts. Library batch `lib-ci-06` linked 26 suites per profile. Delimiters and frame handling are outside this step.
