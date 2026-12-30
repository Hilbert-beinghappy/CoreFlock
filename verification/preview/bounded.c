// SPDX-License-Identifier: AGPL-3.0-only
#include "preview.h"
void check_preview(void)
{
    struct cf_admission v;
    size_t n, pos, count;
    uint64_t r, b;
    __CPROVER_havoc_object(&v);
    __CPROVER_havoc_object(&n);
    __CPROVER_havoc_object(&pos);
    __CPROVER_havoc_object(&count);
    __CPROVER_havoc_object(&r);
    __CPROVER_havoc_object(&b);
    enum result t = verdict(v, n, r, b);
    __CPROVER_assert(!span(n,pos,count) || (pos+count <= n && n <= FRAME_MAX), "preview.span");
    __CPROVER_assert((t == FORMAT) == (n > FRAME_MAX || !r || !b), "preview.format");
    __CPROVER_assert(v.authorized == 1 || t == FORMAT || t == POLICY, "preview.hidden");
    __CPROVER_assert(t != ELIGIBLE || (v.now < v.expiry && v.used <= v.ceiling &&
                     b <= v.ceiling-v.used), "preview.bound");
    __CPROVER_assert(t != CAPACITY || v.used > v.ceiling || b > v.ceiling-v.used, "preview.retry");
    v.bytes = b;
    __CPROVER_assert((t == ELIGIBLE) == (n <= FRAME_MAX && r && cf_admit(v)), "preview.exact");
#ifdef WITNESSES
    __CPROVER_cover(t == ELIGIBLE && r == UINT64_MAX);
    __CPROVER_cover(t == FORMAT && n == 129);
    __CPROVER_cover(t == POLICY && !v.authorized);
    __CPROVER_cover(t == CAPACITY && b == UINT64_MAX);
#endif
}
