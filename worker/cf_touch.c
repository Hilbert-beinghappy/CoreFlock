// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_touch.h"
/*@ requires (0 < pages && pages <= 200704 && tag <= 255) ==> \valid(p+(0..4096*pages-1));
    requires (0 < pages && pages <= 200704 && tag <= 255) ==> \initialized(p+(0..4096*pages-1));
    behavior accept:
      assumes (0 < pages && pages <= 200704 && tag <= 255);
      assigns p[0..4096*pages-1];
      ensures \result == pages;
      ensures \forall integer j; 0 <= j < pages ==> p[j*4096] == tag;
      ensures \forall integer x; 0 <= x < 4096*pages && x % 4096 != 0 ==> p[x] == \old(p[x]);
    behavior refuse:
      assumes !(0 < pages && pages <= 200704 && tag <= 255);
      assigns \nothing;
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_touch(uint8_t *p, uint32_t pages, uint32_t tag)
{
    if (pages == 0 || pages > 200704u || tag > 255u) {
        return 0;
    }
    /*@ loop invariant 0 <= i <= pages;
        loop invariant 4096 * pages <= 822083584;
        loop invariant \forall integer j; 0 <= j < i ==> p[j*4096] == tag;
        loop invariant \forall integer x; 0 <= x < 4096*pages && x % 4096 != 0 ==>
                            p[x] == \at(p[x],Pre);
        loop assigns i, p[0..4096*pages-1];
        loop variant pages - i;
    */
    for (uint32_t i = 0; i < pages; ++i) {
        p[i * 4096u] = (uint8_t)tag;
    }
    return pages;
}
