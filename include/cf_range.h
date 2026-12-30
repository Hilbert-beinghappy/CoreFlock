// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_RANGE_H
#define CF_RANGE_H
#include <stdint.h>

struct cf_span {
    uint64_t lo;
    uint64_t hi;
};

struct cf_plan {
    struct cf_span left;
    struct cf_span body;
    struct cf_span right;
};

/* Values are byte offsets in one parent pool. All output pointers refer to
 * initialized, exclusively owned storage. Returns 1 on success, or 0 with the
 * output unchanged. Carving computes a layout without transferring ownership. */
uint32_t cf_add(uint64_t x, uint64_t y, uint64_t *out);
uint32_t cf_mul(uint64_t x, uint64_t y, uint64_t *out);
uint32_t cf_align(uint64_t x, uint64_t a, uint64_t *out);
uint32_t cf_carve(struct cf_span s, uint64_t n, uint64_t a, struct cf_plan *out);
uint32_t cf_merge(struct cf_span l, struct cf_span r, struct cf_span *out);
#endif
