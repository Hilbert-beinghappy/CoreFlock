// SPDX-License-Identifier: AGPL-3.0-only
#include "job.h"
void check_job(void)
{
    struct job_slot s;
    struct job_context c;
    uint64_t r, op;
    uint32_t touched;
    uint8_t marker;
    int released;
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&c);
    __CPROVER_havoc_object(&r);
    __CPROVER_havoc_object(&op);
    __CPROVER_havoc_object(&touched);
    __CPROVER_havoc_object(&marker);
    __CPROVER_havoc_object(&released);
    enum decision d = decide_job(s,c,r,op);
    c.v.bytes = 4096;
    int paid = cf_admit(c.v) == 1;
    c.v.used = 0;
    c.v.ceiling = 4096;
    int valid = cf_admit(c.v) == 1 && c.principal && r && (op == 1 || op == 2);
    __CPROVER_assert((d == START) == (valid && paid && op == 1 && !s.phase && !s.id && !s.owner), "job.start");
    __CPROVER_assert((d == REPORT) == (valid && s.phase && s.phase <= 3 &&
                     s.id == r && s.owner == c.principal), "job.report");
    __CPROVER_assert(d == REJECT || c.v.now < c.v.expiry, "job.expiry");
    __CPROVER_assert(!s.phase || d != START, "job.once");
    __CPROVER_assert(op != 2 || d != START, "job.query");
    __CPROVER_assert((finish(touched,marker,released) == COMPLETED) ==
                     (touched == 1 && marker == 165 && released == 1), "job.finish");
#ifdef WITNESSES
    __CPROVER_cover(d == START && c.v.actor == 1);
    __CPROVER_cover(d == START && c.v.actor == 2);
    __CPROVER_cover(d == REPORT && op == 2 && !paid);
    __CPROVER_cover(d == REJECT && s.owner != c.principal && valid);
#endif
}
