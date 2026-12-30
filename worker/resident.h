// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_RESIDENT_H
#define CF_RESIDENT_H
#include "cf_octets.h"
#include "cf_service.h"

struct cf_completion { struct cf_octets ticket, event, evidence; };
_Static_assert(sizeof(struct cf_completion) == 12, "completion width");

static inline uint32_t cf_consume(uint32_t phase, uint32_t ticket,
                                  struct cf_completion m, uint32_t live)
{
    return cf_service_step((struct cf_service){
        phase, cf_decode32(m.event), ticket, cf_decode32(m.ticket),
        1, 1, live, cf_decode32(m.evidence)
    });
}

int cf_resident(int input, int output, int owner, int control, int data);
#endif
