// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_chunk.h"

void check_chunk(void)
{
    struct cf_chunk s;
    __CPROVER_havoc_object(&s);
    const uint64_t end = (uint64_t)s.offset + s.count;
    const _Bool session = s.binding && s.binding == s.rx_binding &&
        s.job && s.job == s.rx_job && s.attempt && s.attempt == s.rx_attempt &&
        s.policy && s.policy == s.rx_policy && s.operation && s.operation == s.rx_operation;
    const _Bool identity = s.object && s.object == s.rx_object && s.block == s.rx_block &&
        s.version && s.version == s.rx_version && s.slot && s.slot == s.rx_slot;
    const _Bool span = s.offset == s.cursor && s.count && s.count <= 16384 &&
        end <= s.rx_total && s.rx_total == s.total && s.total <= 2097152;
    const uint32_t r = cf_chunk_end(s);
    __CPROVER_assert(r == ((session && identity && span && s.live == 1) ? end : 0), "chunk.result");
    __CPROVER_assert(!r || (r > s.cursor && r <= s.total), "chunk.progress");
    __CPROVER_assert(!r || (session && identity && s.live == 1), "chunk.current");
    struct cf_chunk duplicate = s;
    duplicate.cursor = r;
    const uint32_t repeated = cf_chunk_end(duplicate);
    __CPROVER_assert(!r || repeated == 0, "chunk.duplicate");
#ifdef WITNESSES
    __CPROVER_cover(r == 2097152 && s.count == 1);
    __CPROVER_cover(r && s.count == 16384 && r < s.total);
    __CPROVER_cover(!r && session && identity && span && !s.live);
    __CPROVER_cover(!r && session && identity && s.offset == s.cursor && end > UINT32_MAX);
    __CPROVER_cover(!r && session && identity && s.count == 1 && s.cursor == s.total);
    __CPROVER_cover(!r && session && span && s.live == 1 && s.rx_block != s.block);
#endif
}
