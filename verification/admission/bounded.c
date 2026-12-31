// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_page_guard.h"
void check_admission(void)
{
    struct cf_admission v;
    __CPROVER_havoc_object(&v);
    const uint32_t ok = cf_admit(v);
    __CPROVER_assert(ok <= 1, "admission.range");
    __CPROVER_assert(!ok || ((v.actor == 1 || v.actor == 2) && v.session &&
        v.session == v.claimed && v.now < v.expiry && v.authorized == 1), "admission.session");
    __CPROVER_assert(!ok || (v.live == 1 && v.policy && v.policy == v.revision &&
        v.approved && v.approved == v.image && !v.changes), "admission.slot");
    __CPROVER_assert(!ok || (v.origin && v.target && v.input <= 1 && v.ancestors <= 1 &&
        (v.origin == v.target || (v.input && v.ancestors))), "admission.route");
    __CPROVER_assert(!ok || (v.output <= v.input && v.output <= v.ancestors), "admission.derived");
    __CPROVER_assert(!ok || (v.bytes && v.used < v.ceiling &&
        v.bytes <= UINT64_MAX-v.used && v.used+v.bytes <= v.ceiling), "admission.bytes");
    const uint32_t width = cf_remote_page_width(v);
    __CPROVER_assert(width == ((ok && v.origin != v.target && v.bytes == 4096) ? 4096u : 0u),
                     "admission.page");
    __CPROVER_assert(!width || (v.input == 1 && v.ancestors == 1), "admission.silent");
#ifdef WITNESSES
    __CPROVER_cover(width == 4096);
    __CPROVER_cover(!width && !v.input && v.ancestors == 1 && v.origin != v.target && v.bytes == 4096);
    __CPROVER_cover(!width && v.input == 1 && !v.ancestors && v.origin != v.target && v.bytes == 4096);
    __CPROVER_cover(ok && v.actor == 1 && v.origin != v.target);
    __CPROVER_cover(ok && v.actor == 2 && v.origin == v.target && !v.input);
    __CPROVER_cover(ok && v.bytes == UINT64_MAX);
    __CPROVER_cover(!ok && v.now == v.expiry);
    __CPROVER_cover(!ok && v.used == UINT64_MAX && v.bytes == 1);
    __CPROVER_cover(!ok && !v.ancestors && v.output);
#endif
}
