// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_decision.h"
/*@ assigns \nothing;
    behavior advance:
      assumes (g > 0 && i > 0 && g == h && i == j && s >= 1 && s <= 4 && e >= 1 && (e <= s || e == 4)) && (s == e && e < 4);
      ensures \result == s+1;
    behavior retain:
      assumes (g > 0 && i > 0 && g == h && i == j && s >= 1 && s <= 4 && e >= 1 && (e <= s || e == 4)) && !(s == e && e < 4);
      ensures \result == s;
    behavior freeze:
      assumes !(g > 0 && i > 0 && g == h && i == j && s >= 1 && s <= 4 && e >= 1 && (e <= s || e == 4));
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_decision(uint32_t g, uint32_t i, uint32_t h, uint32_t j, uint32_t s, uint32_t e)
{
    if (!g || !i || g != h || i != j || !s || s > CF_PAIR_SETTLED ||
        !e || (e > s && e != CF_QUERY)) return CF_FROZEN;
    if (e == s && e != CF_QUERY) return s+1;
    return s;
}
