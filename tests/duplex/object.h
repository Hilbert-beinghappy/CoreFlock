// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_OBJECT_H
#define CF_TEST_OBJECT_H
#include "cf_chunk.h"
#include "cf_octets.h"
#include "cf_receipt.h"

struct trial_key { uint32_t binding, op, total; };
struct span_header { struct cf_octets word[12]; };
_Static_assert(sizeof(struct span_header) == 48, "span header width");

static inline uint32_t span_width(uint32_t total, uint32_t pos)
{
    if (pos >= total) return 0;
    return total-pos > 16384 ? 16384 : total-pos;
}

static inline struct span_header make_span(struct trial_key k, uint32_t pos)
{
    return (struct span_header){{
        cf_encode32(k.binding),cf_encode32(11),cf_encode32(3),cf_encode32(7),
        cf_encode32(k.op),cf_encode32(k.op),cf_encode32(0),cf_encode32(1),
        cf_encode32(k.op),cf_encode32(k.total),cf_encode32(pos),
        cf_encode32(span_width(k.total,pos))
    }};
}

static inline uint32_t propose_span(struct trial_key k, uint32_t pos, struct span_header h)
{
    return cf_chunk_end((struct cf_chunk){
        k.binding,11,3,7,k.op,k.op,0,1,k.op,k.total,pos,1,
        cf_decode32(h.word[0]),cf_decode32(h.word[1]),cf_decode32(h.word[2]),
        cf_decode32(h.word[3]),cf_decode32(h.word[4]),cf_decode32(h.word[5]),
        cf_decode32(h.word[6]),cf_decode32(h.word[7]),cf_decode32(h.word[8]),
        cf_decode32(h.word[9]),cf_decode32(h.word[10]),cf_decode32(h.word[11])
    });
}

static inline uint32_t finish_span(struct trial_key k, uint32_t pos, uint32_t end,
                                   uint32_t count, uint32_t digest)
{
    return cf_receipt_result((struct cf_receipt){
        k.op,pos,end,k.total,k.op,count,1,1,1,digest
    });
}

static inline unsigned flow_op(unsigned round, unsigned sender, unsigned index)
{
    if (round >= 3 || (sender != 1 && sender != 2) || index >= 32) return 0;
    return 129u + 64u*round + 32u*(sender-1u) + index;
}

static inline int active_flow(unsigned mode, unsigned sender)
{
    return (sender == 1 || sender == 2) && (mode == sender || mode == 3);
}
static inline uint32_t object_budget(_Bool sustained)
{
    return sustained ? 30000u : 10000u;
}
#endif
