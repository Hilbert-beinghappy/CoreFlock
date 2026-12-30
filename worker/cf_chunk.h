// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_CHUNK_H
#define CF_CHUNK_H
#include <stdint.h>

struct cf_chunk {
    uint32_t binding, job, attempt, policy, operation, object, block, version, slot, total;
    uint32_t cursor, live;
    uint32_t rx_binding, rx_job, rx_attempt, rx_policy, rx_operation, rx_object;
    uint32_t rx_block, rx_version, rx_slot, rx_total, offset, count;
};

/* Proposed exclusive end only. Advance after an exact transfer and revalidation. */
uint32_t cf_chunk_end(struct cf_chunk v);
#endif
