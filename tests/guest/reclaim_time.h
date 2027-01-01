// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_RECLAIM_TIME_H
#define CF_RECLAIM_TIME_H
#include <stdint.h>
struct reclaim_time {
    uint64_t stop, last, erased, unlocked, removed, written, checked;
};

static inline unsigned full_reclaim(struct reclaim_time t, uint64_t bytes)
{
    if (t.stop > t.last || t.last > t.erased || t.erased > t.unlocked ||
        t.unlocked > t.removed || t.removed > t.written || t.written > t.checked ||
        bytes != 3221225472ULL) return 0;
    return t.written-t.stop <= 5000000000ULL ? 1u : 2u;
}

#endif
