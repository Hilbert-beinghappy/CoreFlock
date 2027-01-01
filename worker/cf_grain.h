// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_GRAIN_H
#define CF_GRAIN_H
#include <stdint.h>

/* One contiguous region. Count useful bytes only once per fetched range. */
struct cf_grain_window {
    uint32_t completed, useful, fetched, extra, budget;
    uint32_t trips, saved, pressure, busy, cancelled;
    uint64_t wait_ns;
};
struct cf_grain_choice { uint32_t level, hot, prefetch, blocked; };

static inline uint32_t cf_grain_bytes(uint32_t level)
{
    return level == 1 ? 4096u : level == 2 ? 65536u :
           level == 3 ? 262144u : level == 4 ? 2097152u : 0;
}

/* Level zero rejects a malformed window. Keep its input for audit. */
static inline struct cf_grain_choice cf_grain_step(uint32_t level, uint32_t hot,
                                                  struct cf_grain_window w)
{
    if (!cf_grain_bytes(level) || hot > 1 || w.completed != 256 || !w.fetched ||
        w.useful > w.fetched || w.fetched > 536870912 || w.saved > w.trips ||
        w.pressure > 1 || w.busy > 1 || w.cancelled > 1)
        return (struct cf_grain_choice){0,0,0,1};
    uint32_t target = level;
    const int high = 4*w.useful >= 3*w.fetched;
    if (4*w.useful < w.fetched || w.extra > w.budget) {
        if (level > 1) --target;
    } else if (hot && high && w.saved && !w.pressure && level < 4) ++target;
    const uint32_t ready = !w.busy && !w.cancelled && !w.pressure;
    const uint32_t remember = ready && level == target && high && w.extra <= w.budget;
    return (struct cf_grain_choice){w.busy || w.cancelled ? level : target,
                                     remember,ready,w.busy || w.cancelled};
}
#endif
