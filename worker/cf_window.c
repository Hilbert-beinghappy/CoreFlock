// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_window.h"

/*@ assigns \nothing;
    behavior small:
      assumes n == 384 && f > 0 && x > 0 && l > 0 && 36*f + 72*x + 3*l <= t;
      ensures \result == 36*f + 72*x + 3*l;
    behavior large:
      assumes n == 1536 && f > 0 && x > 0 && l > 0 && 144*f + 288*x + 3*l <= t;
      ensures \result == 144*f + 288*x + 3*l;
    behavior reject:
      assumes !((n == 384 && f > 0 && x > 0 && l > 0 && 36*f + 72*x + 3*l <= t) || (n == 1536 && f > 0 && x > 0 && l > 0 && 144*f + 288*x + 3*l <= t));
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_window(uint32_t n, uint32_t f, uint32_t x, uint32_t l, uint32_t t)
{
    if ((n != 384 && n != 1536) || !f || !x || !l) return 0;
    const uint64_t total = n == 384
        ? 36ULL*f + 72ULL*x + 3ULL*l
        : 144ULL*f + 288ULL*x + 3ULL*l;
    return total <= t ? (uint32_t)total : 0;
}
