// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_REPLICA_H
#define CF_REPLICA_H
#include <stdint.h>

enum cf_replica_action { CF_ISOLATE, CF_DELIVER, CF_RETRANSMIT };

/* Retransmission never grants a view. Recheck the incoming copy before delivery. */
static inline uint32_t cf_replica(uint32_t manifest, uint32_t authorized,
    uint32_t current, uint32_t ready, uint32_t version, uint32_t observed,
    uint32_t verified)
{
    if (manifest != 1 || authorized != 1 || !version) return CF_ISOLATE;
    if (current == 1) return CF_DELIVER;
    if (!current && ready == 1 && observed == version && verified == 1)
        return CF_RETRANSMIT;
    return CF_ISOLATE;
}

/* Source, received, candidate, resident. State 5 remains quarantined. */
static inline uint32_t cf_replica_stage(uint32_t stage, uint32_t checked)
{
    return stage < 4 && checked == 1 ? stage+1 : 5;
}
#endif
