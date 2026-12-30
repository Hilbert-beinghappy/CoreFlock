// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_service.h"

void check_service(void)
{
    struct cf_service v;
    __CPROVER_havoc_object(&v);
    const uint32_t r = cf_service_step(v);
    const _Bool ok = v.ref && v.ref == v.observed && v.data == 1 &&
        v.control == 1 && v.live == 1 && v.evidence == 1;
    __CPROVER_assert(!r || (r >= CF_IDLE && r <= CF_SETTLING), "service.range");
    __CPROVER_assert((r == CF_IDLE) == (ok &&
        ((v.phase == CF_BINDING && v.event == CF_BOUND) ||
         (v.phase == CF_SETTLING && v.event == CF_SETTLED))), "service.idle");
    __CPROVER_assert((r == CF_RECEIVING) == (ok && v.phase == CF_IDLE &&
        v.event == CF_REQUEST_RESERVED), "service.receive");
    __CPROVER_assert((r == CF_PREPARED) == (ok && v.phase == CF_RECEIVING &&
        v.event == CF_VERIFIED), "service.prepare");
    __CPROVER_assert((r == CF_SETTLING) == (ok && v.phase == CF_PREPARED &&
        v.event == CF_COMMITTED), "service.commit");
#ifdef WITNESSES
    __CPROVER_cover(r == CF_IDLE && v.phase == CF_BINDING);
    __CPROVER_cover(r == CF_IDLE && v.phase == CF_SETTLING);
    __CPROVER_cover(r == CF_RECEIVING);
    __CPROVER_cover(r == CF_PREPARED);
    __CPROVER_cover(r == CF_SETTLING);
    __CPROVER_cover(!r && v.phase == CF_IDLE && !v.data);
#endif
    v.phase = r;
    v.live = 0;
    __CPROVER_assert(!cf_service_step(v), "service.cancel");
}
