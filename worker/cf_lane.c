// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_lane.h"

/*@ assigns \nothing;
    behavior stop:
      assumes (k != 1 || t > 18000000 || c == 0 || e+c >= t || r != 0 || next > t);
      ensures \result == 4294967295;
    behavior send:
      assumes !(k != 1 || t > 18000000 || c == 0 || e+c >= t || r != 0 || next > t) && (next <= e && bytes > 0 && ((lane == 0 && bytes <= 1024) || (lane == 1 && bytes <= 16384)));
      ensures \result == e+1;
    behavior wait:
      assumes !(k != 1 || t > 18000000 || c == 0 || e+c >= t || r != 0 || next > t) && !(next <= e && bytes > 0 && ((lane == 0 && bytes <= 1024) || (lane == 1 && bytes <= 16384)));
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_lane(uint32_t k, uint32_t t, uint32_t e, uint32_t c,
                 uint32_t r, uint32_t next, uint32_t lane, uint32_t bytes)
{
    if (k != 1 || t > 18000000 || !c || e >= t || c >= t-e || r || next > t)
        return UINT32_MAX;
    if (next > e || !bytes || lane > 1)
        return 0;
    return bytes <= (lane ? 16384u : 1024u) ? e+1 : 0;
}
