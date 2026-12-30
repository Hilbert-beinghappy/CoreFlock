// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_DECISION_H
#define CF_DECISION_H
#include <stdint.h>

enum cf_decision_phase { CF_FROZEN, CF_PAIR_PREPARED, CF_PROMISED, CF_PUBLISHED, CF_PAIR_SETTLED };
enum cf_decision_event { CF_PROMISE = 1, CF_PUBLISH, CF_SETTLE, CF_QUERY };

/* Serialized owner only. Freeze on zero. Apply effects only on a strict
 * increase. Query and duplicate events leave the retained phase unchanged. */
uint32_t cf_decision(uint32_t generation, uint32_t id, uint32_t observed_generation,
                     uint32_t observed_id, uint32_t phase, uint32_t event);
#endif
