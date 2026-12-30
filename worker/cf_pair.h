// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PAIR_H
#define CF_PAIR_H
#include <stdint.h>

struct cf_pair {
    uint32_t here, peer, job, attempt, boot, remote, generation;
    uint32_t tick, expiry, stop;
    uint32_t ctrl_here, ctrl_peer, ctrl_job, ctrl_attempt, ctrl_boot, ctrl_remote, ctrl_generation;
    uint32_t ctrl_lane, ctrl_ref, ctrl_flags;
    uint32_t data_here, data_peer, data_job, data_attempt, data_boot, data_remote, data_generation;
    uint32_t data_lane, data_ref, data_flags;
};

/* Locally verified evidence only. No field is a direct wire credential. */
uint32_t cf_pair_ready(const struct cf_pair v);
#endif
