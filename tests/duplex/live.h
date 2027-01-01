// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_LIVE_H
#define CF_TEST_LIVE_H
#include "resident.h"
#include <stddef.h>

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

#include "cf_lane.h"
/* One serialized owner per direction, retained across reconnects. */
struct formal_meter { uint32_t last, ctrl, data; };

static inline uint32_t formal_charge(struct formal_meter *m, uint32_t calibrated,
    uint32_t end, uint32_t elapsed, uint32_t cleanup, uint32_t stop,
    uint32_t lane, uint32_t bytes)
{
    uint32_t d = UINT32_MAX;
    if (elapsed >= m->last && m->ctrl <= end && m->data <= end)
        d = cf_lane(calibrated,end,elapsed,cleanup,stop,
                    lane ? m->data : m->ctrl,lane,bytes);
    if (d == UINT32_MAX) {
        *m = (struct formal_meter){UINT32_MAX,UINT32_MAX,UINT32_MAX};
        return 2;
    }
    m->last = elapsed;
    if (!d) return 0;
    if (lane) m->data = d;
    else m->ctrl = d;
    return 1;
}

#include "cf_pace.h"
struct meter {
    struct cf_pace state;
    struct formal_meter formal;
    uint32_t window, credit;
    unsigned spaced;
    uint64_t start, previous;
    uint64_t bytes[2], received[2];
};

static inline size_t credit_request(unsigned lane, size_t pending)
{
    return lane == 1 && pending > 4096 ? 4096 : pending;
}

static inline uint32_t credit_ack(uint32_t ref, uint32_t end)
{
    if (!ref || ref > 7680 || !end || end > 2097152 || end%262144) return 0;
    return 65536u+8u*(ref-1u)+end/262144u;
}

static inline uint32_t half_ack(uint32_t ref, uint32_t end)
{
    const uint32_t tag = credit_ack(ref,end);
    return tag && !(end%524288) ? tag+65536u : 0;
}

static inline uint32_t read_ack(uint32_t ref, uint32_t end)
{
    const uint32_t tag = half_ack(ref,end);
    return tag ? tag+262144u : 0;
}

static inline size_t window_request(unsigned lane, size_t pending)
{
    return lane == 1 && pending > 8192 ? 8192 : pending;
}

static inline uint32_t window_charge(struct meter *m, uint64_t now, uint32_t lane, uint32_t bytes)
{
    const int stop = m->window > 18000000 || now < m->start || now-m->start >= m->window;
    const uint32_t tick = stop ? 0 : (uint32_t)(now-m->start);
    const uint32_t permit = formal_charge(&m->formal,1,m->window,tick,30000,
                                          stop ? 1u : 0u,lane,bytes);
    if (!m->credit && permit == 1 && lane == 1) m->formal.data = tick+2u;
    return permit;
}

static inline uint32_t charge(struct meter *m, uint64_t now, uint32_t lane, uint32_t bytes)
{
    if (now < m->previous || now < m->start || now - m->start >= 7200000)
        return cf_permit(&m->state,0,lane,bytes,1);
    m->previous = now;
    const uint32_t tick = (uint32_t)(now - m->start);
    const uint32_t permit = cf_permit(&m->state,tick,lane,bytes,0);
    if (m->spaced && permit == 1 && lane == 1)
        m->state.data = tick < 7199996u ? tick+4u : 7200000u;
    return permit;
}

static inline size_t burst(unsigned spaced, unsigned lane, size_t pending)
{
    return spaced && lane == 1 && pending > 4096 ? 4096 : pending;
}

static inline unsigned reply_bytes(unsigned n)
{
    return n >= 2 && n < 200 ? 32u : 16u;
}

static inline unsigned renew(uint64_t last, uint64_t now, unsigned seq, unsigned observed,
                             unsigned full, unsigned live, unsigned revoked)
{
    return remaining(last,now,30000) && seq && seq <= 24 && observed == seq &&
           full == 1 && live == 1 && !revoked ? seq : 0;
}

static inline unsigned locked_slot(unsigned role, unsigned index)
{
    if (!role || role > 2 || index >= 3) return 392;
    if (index == 2) return 384;
    if (role == 1) return index ? 230u : 3u;
    return index ? 383u : 16u;
}

static inline unsigned full_ticket(unsigned slots, unsigned operation, unsigned event)
{
    if ((slots != 384 && slots != 1536) || !operation || operation > 3*slots || event < 2 || event > 5) return 0;
    return 4u*(operation-1u) + event;
}

static inline unsigned supervisor_ticket(unsigned pair_id, unsigned event)
{
    if (!pair_id || pair_id > 96 || event < 2 || event > 5) return 0;
    return 4u*(pair_id-1u) + event;
}
static inline uint64_t wait_add(uint64_t total, uint64_t first, uint64_t last)
{
    if (last < first || last-first >= UINT64_MAX-total) return UINT64_MAX;
    return total + (last-first);
}

static inline unsigned peak_class(uint64_t cap, uint64_t swap, uint64_t before,
                                  uint64_t current, uint64_t high)
{
    if (cap != 268435456 || swap || !before || before > high ||
        !current || current > high || high > cap) return 0;
    return before < high ? 2u : 1u;
}

static inline int reconciled(uint32_t count, uint64_t data, uint64_t ack)
{
    return count <= 32 && data == count*2103296u && ack == count*16u;
}
static inline unsigned alarm_seconds(unsigned mode)
{
    return mode == 8 ? 720u : (mode >= 3 ? 360u : 45u);
}

static inline unsigned calibration_spacing(unsigned mode)
{
    return mode == 31 || mode == 32 ? 0u : 1u;
}

static inline unsigned calibration_profile(unsigned mode)
{
    return calibration_spacing(mode) ? mode : mode-2u;
}

static inline unsigned session_alarm(unsigned mode)
{
    return mode == 27 || mode == 30 ? 1800u : alarm_seconds(mode);
}

static inline unsigned trial_workload(unsigned mode)
{
    return mode == 8 ? 6u : mode;
}

/* The owner maps missing or unauthorized samples to zero. */
static inline unsigned observe_path(unsigned previous, unsigned current)
{
    if ((current == 1 || current == 2) && (!previous || previous == current))
        return current;
    return 3;
}

static inline unsigned retained_pair(unsigned a, unsigned b, unsigned eof)
{
    if (eof != 1) return 0;
    if (a == 1 && b == 2) return 1;
    return a == 3 && b == 3 ? 2u : 0u;
}
#endif
