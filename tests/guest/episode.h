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
#endif
