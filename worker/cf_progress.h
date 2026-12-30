// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PROGRESS_H
#define CF_PROGRESS_H
#include <stdint.h>

struct cf_progress_record {
    uint32_t attempt, seq, id, input, final_version, evict, outbound, verified;
};

/* Start at cursor 1. Only 4*n+1 is success. A zero result aborts this attempt. */
uint32_t cf_progress(uint32_t n, uint32_t a, uint32_t c, struct cf_progress_record e);
#endif
