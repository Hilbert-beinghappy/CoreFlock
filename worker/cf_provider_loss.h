// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PROVIDER_LOSS_H
#define CF_PROVIDER_LOSS_H
#include <stdint.h>

/* Trusted evidence for this single-copy backend. */
enum cf_protection { CF_REBUILD = 1, CF_VOLATILE, CF_SNAPSHOT, CF_REPLICATED };
enum cf_evidence { CF_INPUT_VALID = 1, CF_RECIPE_VALID = 2, CF_RETRY_ALLOWED = 4,
                   CF_COST_APPROVED = 8, CF_LOSS_ACCEPTED = 16 };

static inline uint32_t cf_single_copy(uint32_t kind, uint32_t evidence)
{
    if (kind == CF_REBUILD && evidence ==
        (CF_INPUT_VALID|CF_RECIPE_VALID|CF_RETRY_ALLOWED|CF_COST_APPROVED)) return CF_REBUILD;
    if (kind == CF_VOLATILE && evidence == CF_LOSS_ACCEPTED) return CF_VOLATILE;
    return 0;
}

static inline uint32_t cf_rebuild_attempt(uint32_t kind, uint32_t evidence,
                                          uint32_t previous, uint32_t next)
{
    return cf_single_copy(kind,evidence) == CF_REBUILD && previous && previous < next ? next : 0;
}

struct cf_lost_range { uint64_t offset; uint32_t length, version; };

/* Only after the owner confirms loss of the sole provider. */
static inline struct cf_lost_range cf_lost_block(uint32_t generation, uint32_t observed,
    uint32_t blocks, uint32_t block, uint32_t version)
{
    if (!generation || generation != observed || (blocks != 768 && blocks != 3072) ||
        block >= blocks || !version) return (struct cf_lost_range){0,0,0};
    return (struct cf_lost_range){(uint64_t)block*2097152u,2097152,version};
}

static inline struct cf_lost_range cf_confirmed_loss(uint32_t generation, uint32_t observed,
    uint32_t blocks, uint32_t block, uint32_t seen_block, uint32_t version, uint32_t seen_version)
{
    if (block != seen_block || version != seen_version) return (struct cf_lost_range){0,0,0};
    return cf_lost_block(generation,observed,blocks,block,version);
}
#endif
