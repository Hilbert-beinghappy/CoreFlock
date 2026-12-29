// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_CELL_H
#define CF_CELL_H

#include "cf_bytes.h"

struct cf_cell {
    struct cf_slot slot;
    struct cf_payload payload;
    uint32_t wiped;
};

struct cf_request {
    uint32_t kind;
    uint32_t gen;
    uint32_t seq;
    uint32_t index;
    uint32_t value;
};

enum cf_operation { CF_CONTROL, CF_DATA };

/* Start a new cell with {0}. Keep the cell private and exclusively owned
 * throughout each call. Initialize the separate readback to UINT32_MAX.
 * The controller authenticates each event and must never reset a live cell.
 * Returns 1 if accepted or 0 with the entire state and readback unchanged. */
uint32_t cf_cell_step(struct cf_cell *c, uint32_t op, struct cf_request e, uint32_t *readback);
#endif
