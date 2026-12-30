// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_authority.h"

/*@ assigns \nothing;
    behavior active:
      assumes ((p == 0 && k <= 1 && t <= 7200000) || (p == 1 && k == 1 && t <= 21600000)) && c > 0 && e + c < t && r == 0;
      ensures \result == t-e-c;
    behavior reject:
      assumes !(((p == 0 && k <= 1 && t <= 7200000) || (p == 1 && k == 1 && t <= 21600000)) && c > 0 && e + c < t && r == 0);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_authority(uint32_t p, uint32_t k, uint32_t t,
                      uint32_t e, uint32_t c, uint32_t r)
{
    if (r || !c || e >= t || c >= t-e ||
        !((p == 0 && k <= 1 && t <= 7200000) ||
          (p == 1 && k == 1 && t <= 21600000))) return 0;
    return t-e-c;
}
