// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_MAPPING_H
#define CF_MAPPING_H
#include <stdint.h>

/* All sizes are in bytes. Supply a stable snapshot for the entire call. */
struct cf_mapping {
    uint64_t mode, pid, epoch, base, need;
    uint64_t owner, observed, lo, hi, count;
    uint64_t page, size, rss, anon, locked;
    uint64_t swap, file, shared, ksm, flags;
};

/* 0 refuses, 1 verifies a diagnostic, 2 verifies an M2 pool observation. */
uint32_t cf_check_mapping(const struct cf_mapping *s);
#endif
