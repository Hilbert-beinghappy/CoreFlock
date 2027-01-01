// SPDX-License-Identifier: AGPL-3.0-only
#ifndef GUEST_EPISODE_H
#define GUEST_EPISODE_H
#include <stdint.h>
#include "cf_mapping.h"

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

enum { BLOCK_BYTES = 2097152, LOCAL_BLOCKS = 8, STABLE_BLOCKS = 384 };

static inline uint32_t fill_cursor(uint32_t done, uint32_t got)
{
    if (!got || done >= BLOCK_BYTES || got > BLOCK_BYTES-done) return 0;
    return done+got;
}

static inline uint32_t read_step(uint32_t count, uint32_t phase, uint32_t matched)
{
    if (count != LOCAL_BLOCKS && count != STABLE_BLOCKS) return 0;
    return phase && phase <= 2*count && matched == 1 ? phase+1 : 0;
}

static inline unsigned fresh_tenant(uint64_t previous, uint64_t current,
                                    uint64_t observed, uint64_t checked)
{
    return previous && previous < current && observed == current && checked == 822083584;
}

static inline uint32_t second_slot(uint32_t n, uint32_t side, uint32_t i)
{
    if ((n != 384 && n != 1536) || side > 1 || i >= n) return UINT32_MAX;
    if (!side) return ((n == 384 ? 77u : 1229u)*(2u*n-2u-i))%n;
    return (5u*((7u*i+3u)%n)+1u)%n;
}

static inline uint32_t stream_complete(uint32_t cursor, uint32_t id,
                                       uint32_t verified, uint32_t cleared)
{
    return cursor >= STABLE_BLOCKS && cursor < 2*STABLE_BLOCKS &&
           id == cursor && verified == 1 && cleared == 1 ? cursor+1 : 0;
}

struct reclaim_time {
    uint64_t stop, last, erased, unlocked, removed, written, checked;
};

static inline unsigned reclaim_ok(struct reclaim_time t, uint64_t bytes)
{
    return t.stop <= t.last && t.last <= t.erased && t.erased <= t.unlocked &&
        t.unlocked <= t.removed && t.removed <= t.written && t.written <= t.checked &&
        bytes == 16777216;
}

static inline unsigned reloan_ok(unsigned reason, uint64_t prior, uint64_t current,
    uint64_t observed, unsigned refs, uint64_t locked, uint64_t scanned)
{
    return reason < 3 && prior && current > prior && observed == current &&
        !refs && !locked && scanned == 16777216;
}

struct pool_limits {
    uint64_t memory, combined, ancestor, swap, soft, hard, prior, extra;
    uint64_t io, control, process, grouped;
};

static inline int pool_fits(uint32_t k, struct pool_limits l)
{
    if (k != 1 && k != 4) return 0;
    if (l.memory != k*1073741824ULL || l.combined != l.memory || l.ancestor < l.memory ||
        l.swap || l.grouped != 1 || l.hard < l.soft || l.prior > l.soft ||
        l.extra > l.soft-l.prior) return 0;
    return k*822083584ULL <= l.soft-l.prior-l.extra && l.extra <= l.io &&
        l.io <= k*33554432ULL && l.control <= k*33554432ULL && l.process <= k*50331648ULL;
}

static inline int capacity_fits(unsigned k, uint64_t bytes)
{
    return (k == 1 || k == 4) && bytes && bytes <= k*805306368ULL;
}

static inline int capacity_mapping(unsigned k, struct cf_mapping m)
{
    if (k != 1 && k != 4) return 0;
    const uint64_t n = k*822083584ULL;
    return m.mode == k && m.need == n && m.pid && m.epoch && m.base &&
        m.pid == m.owner && m.observed == m.epoch && m.lo == m.base && m.count == 1 &&
        m.page == 4096 && !(m.base%4096) && m.hi > m.lo && m.hi-m.lo == n &&
        m.size == n && m.rss == n && m.anon == n && m.locked == n &&
        !m.swap && !m.file && !m.shared && !m.ksm && m.flags == 63;
}

static inline int capacity_fresh(uint64_t prior, uint64_t current, uint64_t observed,
                                 uint64_t scanned)
{
    return prior && prior < current && observed == current && scanned == 3288334336ULL;
}
#endif
