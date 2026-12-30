// SPDX-License-Identifier: AGPL-3.0-only
#include "episode.h"
#include "cf_trial.h"

struct record episode(uint32_t stop_after)
{
    struct record r = {0};
    uint32_t action = CF_MAP;
    for (unsigned n = 0; n < 7 && action; ++n) {
        const uint32_t error = perform(action);
        r.order = 10u * r.order + action;
        if (error != 0) {
            if (!r.first) r.first = action;
            r.errors |= 1u << action;
        }
        if (action == stop_after) r.cancel = 1;
        action = cf_trial(action, error, r.cancel);
    }
    if (action) r.errors |= 1u;
    return r;
}
