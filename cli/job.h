// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_JOB_H
#define CF_JOB_H
#include "cf_admission.h"

struct job_context { struct cf_admission v; uint64_t principal; };
struct job_slot { uint64_t owner, id, phase; };
enum decision { REJECT, START, REPORT };
enum phase { EMPTY, ACCEPTED, COMPLETED, FAILED };
enum command { INVALID, SUBMIT, STATUS };

static inline enum decision decide_job(struct job_slot s, struct job_context c,
                                       uint64_t r, uint64_t op)
{
    if (!c.principal || !r || (op != SUBMIT && op != STATUS)) return REJECT;
    c.v.bytes = 4096;
    if (s.phase == EMPTY)
        return !s.owner && !s.id && op == SUBMIT && cf_admit(c.v) ? START : REJECT;
    /* Reading an existing result consumes no additional page budget. */
    c.v.used = 0;
    c.v.ceiling = 4096;
    return s.phase <= FAILED && s.owner == c.principal && s.id == r &&
           cf_admit(c.v) ? REPORT : REJECT;
}

static inline enum phase finish(uint32_t touched, uint8_t marker, int released)
{
    return touched == 1 && marker == 165 && released == 1 ? COMPLETED : FAILED;
}
#endif
