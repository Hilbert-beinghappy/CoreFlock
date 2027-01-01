// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_BACKING_H
#define CF_BACKING_H
#include <stdint.h>

/* The observer must bind one VID 5095 to the current instance. The page
 * counts below are union cardinalities over that mapping and generation,
 * not sums of samples or a VM's working set. */
struct cf_backing {
    uint32_t events, matched, pinned, removed;
    uint32_t pages, touched, tracked, unauthorized, gaps;
};

static inline uint32_t cf_pin_policy(struct cf_backing b)
{
    return b.events == 1 && b.matched == 1 && b.pinned == 1 && b.removed == 1;
}

static inline uint32_t cf_backed_bytes(struct cf_backing b)
{
    return cf_pin_policy(b) && b.pages == 802816 && b.touched == b.pages &&
        b.tracked == b.pages && !b.unauthorized && !b.gaps ? b.pages*4096u : 0;
}
#endif
