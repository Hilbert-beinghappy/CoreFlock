// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_hello.h"

void check_hello(void)
{
    struct cf_hello s;
    __CPROVER_havoc_object(&s);
    const _Bool roles = (s.here == 1 && s.peer == 2) || (s.here == 2 && s.peer == 1);
    const _Bool phase = (s.kind == 1 || s.kind == 2) && (s.lane == 1 || s.lane == 2) &&
        s.rx_kind == s.kind && s.rx_lane == s.lane;
    const _Bool oriented = s.here == s.receiver && s.peer == s.sender &&
        s.boot == s.receiver_boot && s.remote == s.sender_boot && s.boot && s.remote;
    const _Bool current = s.rx_job && s.job == s.rx_job && s.rx_attempt && s.attempt == s.rx_attempt &&
        s.rx_binding && s.binding == s.rx_binding && s.rx_policy && s.policy == s.rx_policy;
    const _Bool supported = s.version == 1 && (s.features & 7) == 7 && (s.features >> 3) == 0;
    const uint32_t r = cf_hello_ready(s);
    __CPROVER_assert(r == (roles && phase && oriented && current && supported), "hello.result");
    __CPROVER_assert(!r || (s.sender != s.here && s.receiver != s.peer), "hello.direction");
    __CPROVER_assert(!r || (current && s.rx_lane == s.lane), "hello.current");
#ifdef WITNESSES
    __CPROVER_cover(r && s.kind == 1 && s.lane == 1);
    __CPROVER_cover(r && s.kind == 2 && s.lane == 2);
    __CPROVER_cover(!r && roles && phase && oriented && current && s.version == 2);
    __CPROVER_cover(!r && roles && phase && oriented && supported && s.rx_binding != s.binding);
    __CPROVER_cover(!r && roles && phase && supported && current && s.sender == s.here);
    __CPROVER_cover(!r && roles && current && oriented && supported && s.rx_lane != s.lane);
#endif
}
