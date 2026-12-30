// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_BYTES_H
#define CF_BYTES_H

#include "cf_slot.h"

struct cf_payload {
    uint8_t b0, b1, b2, b3;
};

enum cf_access_kind {
    CF_READ, CF_WRITE, CF_WIPE
};

/* Pass the current slot and its own exclusive payload under the same lock.
 * Both objects behind pointers must be initialized and disjoint. A successful
 * read writes readback. Wipe clears all four bytes, including padding.
 * Returns 0 on refusal, with payload and readback unchanged. */
uint32_t cf_access(struct cf_slot s, struct cf_payload *p, uint32_t k,
                   uint32_t gen, uint32_t seq, uint32_t index,
                   uint32_t value, uint32_t *readback);
#endif
