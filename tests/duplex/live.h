// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_LIVE_H
#define CF_TEST_LIVE_H
#include "resident.h"

static inline struct cf_completion binding_ticket(_Bool hello, _Bool exchanged)
{
    return (struct cf_completion){cf_encode32(1),cf_encode32(CF_BOUND),
                                  cf_encode32(hello && exchanged ? 1u : 0u)};
}

static inline uint32_t remaining(uint64_t start, uint64_t now, uint32_t budget)
{
    if (now < start || now - start >= budget) return 0;
    return budget - (uint32_t)(now - start);
}
#endif
