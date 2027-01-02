// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_OBJECT_H
#define CF_TEST_OBJECT_H
#include "cf_decision.h"
#include "cf_authority.h"
#include "cf_window.h"
#include "cf_replica.h"

static inline int host_release_command(uint64_t locked, unsigned ready, unsigned command)
{
    return locked == 3288334336ULL && ready == 1 && command == 82;
}

static inline int host_return_observed(uint64_t initial, uint64_t current,
                                        uint64_t before, uint64_t after)
{
    return initial >= current && initial-current >= 3221225472ULL &&
        after >= before && after-before >= 3221225472ULL;
}

static inline unsigned local_threshold(uint64_t idle, uint64_t busy)
{
    return busy <= idle || busy-idle <= 5000000 || busy-idle <= idle/10;
}

static inline unsigned replica_view_bytes(unsigned stage, unsigned directory,
                                          unsigned permission, unsigned verified)
{
    return cf_replica_stage(stage,verified) == 4 &&
        cf_replica(directory,permission,verified,0,2,0,0) == CF_DELIVER ? 2097152u : 0u;
}

static inline int scrub_due(uint64_t start, uint64_t now)
{
    return now >= start && now-start >= 100000000ULL;
}

/* Only 1 permits delivery. A 2 permits a new transfer into scratch,
 * which must itself pass the complete delivery check. */
static inline unsigned integrity_action(unsigned directory, unsigned bytes, unsigned version,
    unsigned digest, unsigned copy, unsigned permission, unsigned checked)
{
    if (directory != 1) return 0;
    if (bytes == 2097152 && version == 2 && digest == 1) return 1;
    return cf_replica(directory,permission,0,copy == 2,2,copy,checked);
}

static inline int page_present(uint64_t entry)
{
    return (entry >> 56) == 129;
}

static inline unsigned page_advance(unsigned index, unsigned count)
{
    return index < 802816 && !(index%512) && count == 512 ? index+count : 0;
}

static inline uint64_t page_file_offset(uint64_t base, uint32_t index)
{
    return (base/4096+index)*8;
}

/* Only completed data-lane frames are counted. A zero cursor is terminal. */
static inline unsigned transfer_step(unsigned n, unsigned role, unsigned cursor,
    unsigned op, uint64_t sent, uint64_t received)
{
    if ((n != 384 && n != 1536) || (role != 1 && role != 2) ||
        !op || op != cursor || op > 3*n) return 0;
    if (sent != (role == 1 || op > n ? 2103296u : 0u) ||
        received != (role == 2 || op > n ? 2103296u : 0u)) return 0;
    return op+1;
}

static inline unsigned withdraw_version(unsigned role, unsigned cursor, unsigned id)
{
    return id < 1536 && (role == 1 || role == 2) && cursor == 1536*role+1 ? role : 0;
}

static inline int pool_fits(unsigned blocks, unsigned durable)
{
    return blocks && durable <= 1 && blocks*(1ULL+durable) <= 3072;
}

static inline unsigned lost_version(unsigned epoch, unsigned reply, unsigned cursor, unsigned id)
{
    return epoch && epoch == reply && cursor == 1537 && id >= 1536 && id < 3072 ? 1u : 0u;
}

static inline unsigned dependency_pick(unsigned slots, unsigned phase, unsigned draw)
{
    return (slots == 384 || slots == 1536) && phase < 2 ? slots+1 + slots*phase + draw%slots : 0;
}

static inline unsigned dependency_next(unsigned slots, unsigned state, unsigned op, unsigned reply,
                                       uint64_t bytes, unsigned verified)
{
    if ((slots != 384 && slots != 1536) || op <= slots || op > 3*slots || op != reply || verified != 1) return 0;
    if (state == 1 && !bytes) return 2;
    return state == 2 && bytes == 2103296 ? 3u : 0u;
}

static inline unsigned dependency_work(unsigned slots, unsigned f, unsigned x, unsigned local, unsigned setup)
{
    if (slots != 384 && slots != 1536) return 0;
    const unsigned cap = slots == 1536 ? 18000000u : 7200000u;
    const uint64_t total = (slots == 1536 ? 144ULL : 36ULL)*(f+(uint64_t)x) + 3ULL*local + 180000;
    return f && x && local && total+setup <= cap ? (unsigned)(total-30000) : 0;
}

static inline unsigned trial_work(unsigned slots, unsigned f, unsigned x, unsigned local, unsigned setup)
{
    const unsigned cap = slots == 1536 ? 18000000u : 21600000u;
    if (setup >= cap) return 0;
    const unsigned end = cf_window(slots,f,x,local,cap-setup);
    return cf_authority(1,1,end,0,30000,0);
}

static inline unsigned trial_failure(unsigned slots, unsigned op, unsigned stage)
{
    if ((slots != 384 && slots != 1536) || !op || op > 3*slots || !stage || stage > 8) return 0;
    return 8u*(op-1u)+stage;
}

static inline unsigned trial_stall(unsigned sample)
{
    if (!sample || sample > 75000) return 0;
    return sample < 7500 ? 30000u : 4u*sample;
}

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

static inline unsigned full_slot(unsigned n, unsigned role, unsigned phase, unsigned i)
{
    if (n != 384 && n != 1536) return UINT32_MAX;
    if (!role || role > 2 || phase > 2 || i >= n) return n;
    if (!phase) return i;
    if (phase == 1) return role == 1 ? i : (5u*i+1u)%n;
    if (role == 1) return ((n == 384 ? 77u : 1229u)*(2*n-2-i))%n;
    return (5u*((7u*i+3u)%n)+1u)%n;
}

static inline unsigned matched_fill(unsigned n, unsigned i)
{
    return (n == 384 || n == 1536) && i < n ? 1u+(5u*i+1u)%n : 0;
}

static inline unsigned matched_swap(unsigned n, unsigned i)
{
    return (n == 384 || n == 1536) && i < n ? n+1u+i : 0;
}

static inline unsigned calibration_step(unsigned slots, unsigned count, unsigned cursor, unsigned op, unsigned ready)
{
    if ((slots != 384 && slots != 1536) || (count != 8 && count != 96) || !cursor || cursor > 2*count || ready != 1) return 0;
    const unsigned expected = cursor <= count ? matched_fill(slots,cursor-1) : matched_swap(slots,cursor-1-count);
    return op == expected ? cursor+1 : 0;
}

static inline unsigned sparse_step(unsigned cursor, unsigned op, unsigned ready)
{
    const unsigned ops[] = {17,384,388,615,769};
    return cursor && cursor <= 5 && ready == 1 && ops[cursor-1] == op ? cursor+1 : 0;
}

static inline unsigned manifest_offset(unsigned slots, unsigned block, unsigned version)
{
    if (slots != 384 && slots != 1536) return UINT32_MAX;
    if (block >= 2*slots || !version || version > 2) return 128*slots;
    return block*64u+(version-1u)*32u;
}

struct pool_key {
    uint32_t binding, job, attempt, policy, object, operation, sender, slots;
};

static inline uint32_t pool_wire(uint32_t n, uint32_t op, uint32_t sender)
{
    if ((n != 384 && n != 1536) || !op || op > 3*n || !sender || sender > 2) return 0;
    if (op <= n) return sender == 1 ? op : 0;
    return n+2u*(op-n-1u)+sender;
}

static inline uint32_t pool_block(uint32_t n, uint32_t op, uint32_t sender)
{
    if (!pool_wire(n,op,sender)) return UINT32_MAX;
    if (op <= n) return n-1u+op;
    if (op <= 2*n) return sender == 1 ? op-n-1u : n+(5u*(op-n-1u)+1u)%n;
    return sender == 1 ? 4*n-op : (7u*(op-2*n-1u)+3u)%n;
}

static inline uint32_t pool_version(uint32_t n, uint32_t op, uint32_t sender)
{
    if (!pool_wire(n,op,sender)) return 0;
    return op <= n || (op <= 2*n && sender == 2) ? 1u : 2u;
}

static inline struct span_header pool_span(struct pool_key k, uint32_t pos)
{
    const uint32_t op = k.operation;
    return (struct span_header){{
        cf_encode32(k.binding),cf_encode32(k.job),cf_encode32(k.attempt),cf_encode32(k.policy),
        cf_encode32(pool_wire(k.slots,op,k.sender)),cf_encode32(k.object),cf_encode32(pool_block(k.slots,op,k.sender)),
        cf_encode32(pool_version(k.slots,op,k.sender)),cf_encode32(op <= k.slots ? op : k.slots+1u),
        cf_encode32(2097152),cf_encode32(pos),cf_encode32(16384)
    }};
}

static inline uint32_t pool_end(struct pool_key k, uint32_t pos, struct span_header h)
{
    const uint32_t op = k.operation;
    if (!pool_wire(k.slots,op,k.sender) || pos%16384 || cf_decode32(h.word[11]) != 16384) return 0;
    return cf_chunk_end((struct cf_chunk){
        k.binding,k.job,k.attempt,k.policy,pool_wire(k.slots,op,k.sender),k.object,pool_block(k.slots,op,k.sender),
        pool_version(k.slots,op,k.sender),op <= k.slots ? op : k.slots+1u,2097152,pos,1,
        cf_decode32(h.word[0]),cf_decode32(h.word[1]),cf_decode32(h.word[2]),
        cf_decode32(h.word[3]),cf_decode32(h.word[4]),cf_decode32(h.word[5]),
        cf_decode32(h.word[6]),cf_decode32(h.word[7]),cf_decode32(h.word[8]),
        cf_decode32(h.word[9]),cf_decode32(h.word[10]),cf_decode32(h.word[11])
    });
}

static inline unsigned swap_source(unsigned commits, unsigned role)
{
    if (!role || role > 2) return 0;
    return commits%2 ? 3u-role : role;
}
static inline unsigned object_version(unsigned op)
{
    return op == 515 || op == 516 ? 2u : 1u;
}

static inline unsigned object_id(struct trial_key k)
{
    if (k.op == 516) return 515;
    if (k.op == 514) return 513;
    if (k.op < 321 || k.op > 512) return k.op;
    return swap_source((k.op-321)/2,1+(k.op-321)%2);
}

static inline struct span_header make_span(struct trial_key k, uint32_t pos)
{
    return (struct span_header){{
        cf_encode32(k.binding),cf_encode32(11),cf_encode32(3),cf_encode32(7),
        cf_encode32(k.op),cf_encode32(object_id(k)),cf_encode32(0),cf_encode32(object_version(k.op)),
        cf_encode32(k.op),cf_encode32(k.total),cf_encode32(pos),
        cf_encode32(span_width(k.total,pos))
    }};
}

static inline uint32_t propose_span(struct trial_key k, uint32_t pos, struct span_header h)
{
    return cf_chunk_end((struct cf_chunk){
        k.binding,11,3,7,k.op,object_id(k),0,object_version(k.op),k.op,k.total,pos,1,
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
static inline unsigned swap_step(unsigned phase, unsigned event, unsigned pair_id,
                                 unsigned incoming, unsigned live, unsigned evidence)
{
    return phase < 7 && event == phase+1 && pair_id && pair_id <= 96 &&
           incoming == pair_id && live == 1 && evidence == 1 ? event : 0;
}

static inline unsigned swap_op(unsigned pair_id, unsigned sender)
{
    if (!pair_id || pair_id > 96 || !sender || sender > 2) return 0;
    return 320u + 2u*(pair_id-1u) + sender;
}


static inline unsigned withheld_step(unsigned phase, unsigned op, unsigned bytes, unsigned matched)
{
    if (op != 514 || matched != 1) return 0;
    if (phase == 1 && !bytes) return 2;
    return phase == 2 && bytes == 2097152 ? 3u : 0u;
}

static inline int held_balance(uint64_t tx, uint64_t rx, uint64_t ctrl, uint64_t reply)
{
    return tx == 2103296 && rx == 2103296 && ctrl == 128 && reply == 128;
}

static inline unsigned slot_action(unsigned hashed, unsigned same)
{
    if (hashed != 1) return 0;
    if (!same) return 2;
    return same == 1 ? 1u : 0u;
}

static inline unsigned page_offset(unsigned page)
{
    return page < 512 ? 4096u*page : 2097152u;
}

static inline int old_content(unsigned op, unsigned bytes, unsigned hashed,
                              unsigned original, unsigned current)
{
    return op == 516 && bytes == 2097152 && hashed == 1 && original == 1 && !current;
}

static inline unsigned cut_offset(unsigned truncated)
{
    return !truncated ? 1048576u : truncated == 1 ? 1048575u : 0u;
}

static inline int cut_observed(unsigned truncated, unsigned payload, uint64_t wire, unsigned eof)
{
    return truncated <= 1 && payload == cut_offset(truncated) &&
           wire == (uint64_t)payload + 64*48 && eof == 1;
}

static inline unsigned char cut_marker(unsigned i, unsigned role)
{
    return (unsigned char)(128u+((uint64_t)i+(role == 2))%127u);
}

static inline unsigned abort_class(unsigned phase, unsigned decisions, unsigned eof,
                                   uint64_t sent, uint64_t received)
{
    if (decisions || eof != 1 || sent != received) return 0;
    if (phase == 2 && !sent) return 1;
    return phase == 4 && sent == 2103296 ? 2u : 0u;
}
#endif
