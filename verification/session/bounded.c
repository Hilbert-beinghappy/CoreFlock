// SPDX-License-Identifier: AGPL-3.0-only
#include "binding.h"

void check_binding(void)
{
    struct cf_pair a, b;
    uint32_t policy, remote, kind, phase, lane;
    __CPROVER_havoc_object(&a);
    __CPROVER_havoc_object(&b);
    __CPROVER_havoc_object(&policy);
    __CPROVER_havoc_object(&remote);
    __CPROVER_havoc_object(&kind);
    __CPROVER_havoc_object(&phase);
    __CPROVER_havoc_object(&lane);
    const struct record ctrl = emit_record(b,remote,phase,1);
    const struct record data = emit_record(b,remote,phase,lane);
    const uint32_t ok = accept_records(a,policy,kind,ctrl,data);
    const _Bool roles = a.here == b.peer && a.peer == b.here;
    const _Bool boots = a.boot == b.remote && a.remote == b.boot;
    const _Bool fresh = a.job == b.job && a.attempt == b.attempt &&
        a.generation == b.generation && policy == remote && policy != 0;
    const _Bool protocol = (kind == 1 || kind == 2) && phase == kind && lane == 2;
    __CPROVER_assert(ok == (cf_pair_ready(a) && roles && boots && fresh && protocol), "session.exact");
    __CPROVER_assert(!ok || (a.ctrl_ref != a.data_ref && a.ctrl_flags == 31 &&
                            a.data_flags == 31), "session.distinct");
    __CPROVER_assert(!ok || (!a.stop && a.tick < a.expiry), "session.live");
    __CPROVER_assert(!ok || (fresh && roles && boots), "session.current");
#ifdef WITNESSES
    __CPROVER_cover(ok && phase == 1);
    __CPROVER_cover(ok && phase == 2);
    __CPROVER_cover(!ok && cf_pair_ready(a) && roles && boots && fresh && lane == 1);
    __CPROVER_cover(!ok && cf_pair_ready(a) && roles && boots && fresh && phase != kind);
    __CPROVER_cover(!ok && cf_pair_ready(a) && roles && boots && protocol && policy != remote);
    __CPROVER_cover(!ok && roles && boots && fresh && protocol && a.stop == 1);
#endif
}
