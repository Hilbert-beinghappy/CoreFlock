// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_CAPACITY_MAPPING_H
#define CF_TEST_CAPACITY_MAPPING_H
#include "cf_mapping.h"

static inline int capacity_mapping(unsigned k, struct cf_mapping m)
{
    if (k != 1 && k != 4) return 0;
    const uint64_t n = k*822083584ULL;
    return m.mode == k && m.need == n && m.pid && m.epoch && m.base &&
        m.pid == m.owner && m.observed == m.epoch && m.lo == m.base && m.count == 1 &&
        m.page == 4096 && !(m.base%4096) && m.hi > m.lo && m.hi-m.lo == n &&
        m.size == n && m.rss == n && m.anon == n && m.locked == n &&
        !m.swap && !m.file && !m.shared && !m.ksm && m.flags == 63;
}

#endif
