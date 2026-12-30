// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_pair.h"

struct cf_binding {
    uint32_t here, peer, job, attempt, boot, remote, generation;
};
struct cf_channel {
    struct cf_binding key;
    uint32_t lane, ref, flags;
};
static _Bool same(struct cf_binding a, struct cf_binding b)
{
    return a.here == b.here && a.peer == b.peer && a.job == b.job &&
           a.attempt == b.attempt && a.boot == b.boot && a.remote == b.remote &&
           a.generation == b.generation;
}

void check_pair(void)
{
    struct cf_pair s;
    __CPROVER_havoc_object(&s);
    const struct cf_binding k = {s.here,s.peer,s.job,s.attempt,s.boot,s.remote,s.generation};
    const struct cf_channel c = {{s.ctrl_here,s.ctrl_peer,s.ctrl_job,s.ctrl_attempt,
        s.ctrl_boot,s.ctrl_remote,s.ctrl_generation},s.ctrl_lane,s.ctrl_ref,s.ctrl_flags};
    const struct cf_channel d = {{s.data_here,s.data_peer,s.data_job,s.data_attempt,
        s.data_boot,s.data_remote,s.data_generation},s.data_lane,s.data_ref,s.data_flags};
    const _Bool pair = k.here && k.peer && k.here < 3 && k.peer < 3 && k.here != k.peer;
    const _Bool ids = k.job && k.attempt && k.boot && k.remote && k.generation &&
        same(k, c.key) && same(c.key, d.key);
    const _Bool live = !s.stop && s.tick < s.expiry && s.expiry <= 7200000;
    const _Bool channels = c.lane == 1 && d.lane == 2 && c.ref && d.ref && c.ref != d.ref &&
        (c.flags & d.flags) == 31 && (c.flags | d.flags) == 31;
    const uint32_t r = cf_pair_ready(s);
    __CPROVER_assert(r == (pair && ids && live && channels), "pair.result");
    __CPROVER_assert(!r || (c.flags == 31 && d.flags == 31), "pair.both");
    __CPROVER_assert(!r || (same(k, d.key) && s.tick < 7200000), "pair.current");
#ifdef WITNESSES
    __CPROVER_cover(r && k.here == 1 && s.tick == 7199999);
    __CPROVER_cover(r && k.here == 2);
    __CPROVER_cover(!r && pair && ids && live && c.flags == 31 && !d.flags);
    __CPROVER_cover(!r && pair && ids && live && c.ref && c.ref == d.ref);
    __CPROVER_cover(!r && pair && channels && live && k.attempt != d.key.attempt);
    __CPROVER_cover(!r && pair && ids && channels && s.stop);
#endif
}
