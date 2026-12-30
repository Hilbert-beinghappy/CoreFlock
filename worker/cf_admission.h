// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_ADMISSION_H
#define CF_ADMISSION_H
#include <stdint.h>

/* Trusted owner snapshot. Never deserialize this struct from client input. */
struct cf_admission {
    uint64_t actor, session, claimed, now, expiry;
    uint64_t policy, revision, approved, image, changes;
    uint64_t origin, target, input, ancestors, output;
    uint64_t ceiling, used, bytes, live, authorized;
};

/* Preflight only. Caller serializes validation and reservation at the root. */
uint32_t cf_admit(struct cf_admission v);
#endif
