// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_mapping.h"

void check_mapping(void)
{
    struct cf_mapping s;
    __CPROVER_havoc_object(&s);
    const struct cf_mapping old = s;
    const _Bool consistent =
        s.pid && s.owner == s.pid && s.epoch && s.epoch == s.observed &&
        s.base && s.lo == s.base && !(s.base & 4095u) && s.count == 1 && s.page == 4096 &&
        s.need <= UINT64_MAX - s.base && s.hi == s.base + s.need &&
        s.need == s.size && s.size == s.rss && s.rss == s.anon && s.anon == s.locked &&
        !(s.swap | s.file | s.shared | s.ksm) && s.flags == 63;
    const _Bool probe = consistent && !s.mode && s.need == (16u << 20);
    const _Bool pool = consistent && s.mode == 1 && s.need == (392u << 21);
    const uint32_t code = cf_check_mapping(&s);
    __CPROVER_assert((code == 1) == probe, "mapping.probe");
    __CPROVER_assert((code == 2) == pool, "mapping.pool");
    __CPROVER_assert((code == 0) == (!probe && !pool), "mapping.deny");
    __CPROVER_assert(s.mode == old.mode && s.pid == old.pid && s.epoch == old.epoch &&
                      s.base == old.base && s.need == old.need && s.owner == old.owner &&
                      s.observed == old.observed && s.lo == old.lo && s.hi == old.hi &&
                      s.count == old.count && s.page == old.page && s.size == old.size &&
                      s.rss == old.rss && s.anon == old.anon && s.locked == old.locked &&
                      s.swap == old.swap && s.file == old.file && s.shared == old.shared &&
                      s.ksm == old.ksm && s.flags == old.flags, "mapping.unchanged");
#ifdef WITNESSES
    __CPROVER_cover(code == 1);
    __CPROVER_cover(code == 2);
    __CPROVER_cover(!code && s.need == 822083584 && s.locked == 822083583);
    __CPROVER_cover(!code && s.need == 822083584 && s.rss == 822079488);
    __CPROVER_cover(!code && s.file && s.mode == 1);
    __CPROVER_cover(!code && s.hi < s.lo);
#endif
}
