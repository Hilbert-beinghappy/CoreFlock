// SPDX-License-Identifier: AGPL-3.0-only
#ifndef TEST_RECORD_INPUT_H
#define TEST_RECORD_INPUT_H
#include <stddef.h>
#include "../session/binding.h"

static struct cf_pair authority(uint32_t role, uint32_t generation)
{
    return (struct cf_pair){
        .here=role, .peer=3u-role, .job=11, .attempt=3,
        .boot=role+3u, .remote=6u-role, .generation=generation
    };
}

/* Phase 1 goes to B. Phase 2 goes to A. The caller supplies the expected
 * phase and lane independently of the incoming bytes. */
static uint32_t inspect_record(struct record m, size_t count, int clean,
                               uint32_t phase, uint32_t lane, uint32_t generation)
{
    if (!clean || count != sizeof m || (phase != 1 && phase != 2)) return 0;
    return receive_record(authority(3u-phase,generation),7,phase,lane,m);
}
#endif
