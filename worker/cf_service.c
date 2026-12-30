// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_service.h"
/*@ assigns \nothing;
    behavior advance:
      assumes v.phase >= 1 && v.phase <= 5 && v.event == v.phase && v.ref != 0 && v.observed == v.ref && v.control == 1 && v.data == 1 && v.live == 1 && v.evidence == 1 && v.phase < 5;
      ensures \result == v.phase + 1;
    behavior settle:
      assumes v.phase >= 1 && v.phase <= 5 && v.event == v.phase && v.ref != 0 && v.observed == v.ref && v.control == 1 && v.data == 1 && v.live == 1 && v.evidence == 1 && v.phase == 5;
      ensures \result == 2;
    behavior stop:
      assumes !(v.phase >= 1 && v.phase <= 5 && v.event == v.phase && v.ref != 0 && v.observed == v.ref && v.control == 1 && v.data == 1 && v.live == 1 && v.evidence == 1);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_service_step(const struct cf_service v)
{
    if (v.phase < 1 || v.phase > 5 || v.event != v.phase ||
        v.ref == 0 || v.observed != v.ref || v.control != 1 ||
        v.data != 1 || v.live != 1 || v.evidence != 1) {
        return 0;
    }
    if (v.phase == 5) return 2;
    return v.phase + 1u;
}
