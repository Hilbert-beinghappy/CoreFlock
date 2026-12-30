// SPDX-License-Identifier: AGPL-3.0-only
#ifndef GUEST_EPISODE_H
#define GUEST_EPISODE_H
#include <stdint.h>

struct record {
    uint32_t order, first, cancel, errors;
};

/* Measurement boundary. The fixture records each actual effect separately. */
uint32_t perform(uint32_t action);
struct record episode(uint32_t stop_after);

static inline int single_fits(uint64_t stable, uint64_t scratch, uint64_t need)
{
    return stable == 805306368 && scratch == 16777216 && need && need <= stable;
}

static inline uint8_t marker(uint32_t i)
{
    return (uint8_t)(i % 256u);
}

static inline uint8_t invert(uint8_t b)
{
    return (uint8_t)(255u-b);
}
#endif
