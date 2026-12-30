// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_receipt.h"

void check_receipt(void)
{
    struct cf_receipt v;
    __CPROVER_havoc_object(&v);
    const uint64_t end = (uint64_t)v.cursor + v.count;
    const _Bool live = v.completed && v.completed == v.ref &&
        v.live == 1 && v.io == 1 && v.source == 1;
    const _Bool exact = v.count && v.count <= 16384 && end == v.finish &&
        end <= v.total && v.total <= 2097152;
    const uint32_t r = cf_receipt_result(v);
    __CPROVER_assert(r <= 2, "receipt.range");
    __CPROVER_assert((r == 1) == (live && exact && end < v.total && !v.digest), "receipt.more");
    __CPROVER_assert((r == 2) == (live && exact && end == v.total && v.digest == 1), "receipt.ready");
    v.ref = 0;
    __CPROVER_assert(!cf_receipt_result(v), "receipt.consumed");
#ifdef WITNESSES
    __CPROVER_cover(r == 1 && v.count == 16384);
    __CPROVER_cover(r == 2 && v.count == 1 && end == 2097152);
    __CPROVER_cover(!r && live && exact && end == v.total && v.digest == 0);
    __CPROVER_cover(!r && live && exact && end < v.total && v.digest == 1);
    __CPROVER_cover(!r && live && end < v.finish && v.count > 0);
    __CPROVER_cover(!r && exact && v.digest == 1 && !v.live);
#endif
}
