// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_lease.h"

/*@ logic integer cf_lease_phase(integer m) = m == 1 ? 1 : m == 2 ? 2 : m == 3 ? 3 : m == 4 ? 2 : m == 5 ? 2 : m == 6 ? 5 : m == 7 ? 6 : m == 8 ? 4 : m == 9 ? 6 : m == 10 ? 4 : 0;
    logic integer cf_lease_row_0(integer k) = k == 0 ? 16 : k == 6 ? 202 : k == 9 ? 202 : 10;
    logic integer cf_lease_row_1(integer k) = k == 1 ? 33 : k == 5 ? 118 : k == 6 ? 119 : k == 9 ? 119 : k == 11 ? 2 : k == 12 ? 131 : 26;
    logic integer cf_lease_row_2(integer k) = k == 2 ? 52 : k == 5 ? 134 : k == 6 ? 119 : k == 9 ? 119 : 42;
    logic integer cf_lease_row_3(integer k) = k == 3 ? 69 : k == 5 ? 102 : k == 6 ? 119 : k == 9 ? 119 : 58;
    logic integer cf_lease_row_4(integer k) = k == 4 ? 90 : k == 5 ? 134 : k == 6 ? 119 : k == 9 ? 119 : 74;
    logic integer cf_lease_row_5(integer k) = k == 5 ? 151 : k == 6 ? 151 : k == 9 ? 151 : 90;
    logic integer cf_lease_row_6(integer k) = k == 6 ? 119 : k == 7 ? 133 : k == 9 ? 119 : 106;
    logic integer cf_lease_row_7(integer k) = k == 7 ? 137 : 122;
    logic integer cf_lease_row_8(integer k) = k == 6 ? 119 : k == 8 ? 8 : k == 9 ? 119 : 138;
    logic integer cf_lease_row_9(integer k) = k == 7 ? 169 : 154;
    logic integer cf_lease_row_10(integer k) = k == 6 ? 151 : k == 8 ? 184 : k == 9 ? 151 : 170;
    logic integer cf_lease_row_11(integer k) = 186;
    logic integer cf_lease_row_12(integer k) = k == 10 ? 10 : 202;
    logic integer cf_lease_code(integer m, integer k) =
        m < 7 ? (m == 0 ? cf_lease_row_0(k) : m == 1 ? cf_lease_row_1(k) : m == 2 ? cf_lease_row_2(k) : m == 3 ? cf_lease_row_3(k) : m == 4 ? cf_lease_row_4(k) : m == 5 ? cf_lease_row_5(k) : m == 6 ? cf_lease_row_6(k) : 16*m + 10) :
                (m == 7 ? cf_lease_row_7(k) : m == 8 ? cf_lease_row_8(k) : m == 9 ? cf_lease_row_9(k) : m == 10 ? cf_lease_row_10(k) : m == 11 ? cf_lease_row_11(k) : m == 12 ? cf_lease_row_12(k) : 16*m + 10);
    logic integer cf_lease_op(integer m, integer k) = cf_lease_code(m,k) % 16;
    logic integer cf_lease_mode(integer m, integer b, integer k) =
        k == 8 && m == 8 && b == 4294967295 ? 12 : cf_lease_code(m,k) / 16;
    logic integer cf_lease_boot(integer b, integer k) = k == 9 ? b + 1 : b;
    logic integer cf_lease_gen(integer g, integer op) = op == 0 ? g + 1 : g;
    logic integer cf_lease_seq(integer n, integer op) = op == 0 ? 0 : (op == 4 ? n + 1 : n);
    logic integer cf_lease_size(integer op) = op == 0 ? 4 : 0;
    logic integer cf_lease_used(integer u, integer op, integer p) =
        p == 0 ? 0 : (op == 0 ? 4 : u);
    predicate cf_lease_window(integer b, integer k) =
        b < 4294967295 || (b == 4294967295 && 5 <= k && k <= 8);
    predicate cf_lease_room(integer g, integer n, integer op) =
        (op != 0 || g < 4294967295) && (op != 4 || n < 4294967295);
    predicate cf_lease_commit(integer m, integer b, integer g, integer n,
                              integer k, integer eb, integer eg, integer ev) =
        ev == 1 && eb == b && eg == g && cf_lease_window(b,k) &&
        cf_lease_room(g,n,cf_lease_op(m,k)) && (cf_lease_mode(m,b,k) != m || k == 9);
*/

/* The quotient by 16 is the next mode, the remainder a Ledger action.
 * Action 10 leaves the local slot unchanged. See Lease.unpack. */
/*@ requires m <= 12;
    assigns \nothing;
    ensures \result == cf_lease_code(m,k);
    ensures \result <= 202;
*/
static uint32_t transfer_code(uint32_t m, uint32_t k)
{
    switch (m) {
    case 0: return k == 0 ? 16u : k == 6 ? 202u : k == 9 ? 202u : 10u;
    case 1: return k == 1 ? 33u : k == 5 ? 118u : k == 6 ? 119u : k == 9 ? 119u :
                   k == 11 ? 2u : k == 12 ? 131u : 26u;
    case 2: return k == 2 ? 52u : k == 5 ? 134u : k == 6 ? 119u : k == 9 ? 119u : 42u;
    case 3: return k == 3 ? 69u : k == 5 ? 102u : k == 6 ? 119u : k == 9 ? 119u : 58u;
    case 4: return k == 4 ? 90u : k == 5 ? 134u : k == 6 ? 119u : k == 9 ? 119u : 74u;
    case 5: return k == 5 ? 151u : k == 6 ? 151u : k == 9 ? 151u : 90u;
    case 6: return k == 6 ? 119u : k == 9 ? 119u : k == 7 ? 133u : 106u;
    case 7: return k == 7 ? 137u : 122u;
    case 8: return k == 6 ? 119u : k == 9 ? 119u : k == 8 ? 8u : 138u;
    case 9: return k == 7 ? 169u : 154u;
    case 10: return k == 6 ? 151u : k == 9 ? 151u : k == 8 ? 184u : 170u;
    case 11: return 186u;
    default:
        if (k == 10) return 10u;
        return 202u;
    }
}

/*@ assigns \nothing;
    ensures \result == cf_lease_phase(m);
*/
static uint32_t lease_phase(uint32_t m)
{
    switch (m) {
    case 1: return CF_RESERVED;
    case 2: case 4: case 5: return CF_LIVE;
    case 3: return CF_BUSY;
    case 6: return CF_WAIT;
    case 7: case 9: return CF_ISOLATED;
    case 8: case 10: return CF_DRAIN;
    default: return CF_FREE;
    }
}

/*@ requires \valid(s);
    requires s->mode <= 12 && s->boot > 0;
    requires s->slot.phase == cf_lease_phase(s->mode) && s->slot.phase <= 6;
    requires s->slot.used <= 4 && ((s->slot.phase == 0) <==> (s->slot.used == 0));
    requires s->slot.phase == 0 || s->slot.gen > 0;
    assigns *s;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> cf_lease_commit(\old(s->mode),\old(s->boot),\old(s->slot.gen),\old(s->slot.seq),e.kind,e.boot,e.gen,e.evidence);
    ensures \result == 0 ==> (s->mode == \old(s->mode) &&
        s->boot == \old(s->boot) &&
        s->slot.phase == \old(s->slot.phase) &&
        s->slot.gen == \old(s->slot.gen) &&
        s->slot.seq == \old(s->slot.seq) &&
        s->slot.used == \old(s->slot.used));
    ensures \result == 1 ==> (s->mode == cf_lease_mode(\old(s->mode),\old(s->boot),e.kind) &&
        s->boot == cf_lease_boot(\old(s->boot),e.kind) &&
        s->slot.phase == cf_lease_phase(s->mode) &&
        s->slot.gen == cf_lease_gen(\old(s->slot.gen),cf_lease_op(\old(s->mode),e.kind)) &&
        s->slot.seq == cf_lease_seq(\old(s->slot.seq),cf_lease_op(\old(s->mode),e.kind)) &&
        s->slot.used == cf_lease_used(\old(s->slot.used),cf_lease_op(\old(s->mode),e.kind),s->slot.phase));
*/
uint32_t cf_lease_step(struct cf_lease *s, struct cf_notice e)
{
    const uint32_t k = e.kind;
    if (e.evidence != 1 || e.boot != s->boot || e.gen != s->slot.gen) return 0u;
    if (s->boot == UINT32_MAX && (k < 5 || k > 8)) return 0u;

    const uint32_t code = transfer_code(s->mode, k);
    const uint32_t op = code % 16u;
    const uint32_t mode = k == 8 && s->mode == 8 && s->boot == UINT32_MAX ? 12u : code / 16u;
    if (mode == s->mode && k != 9) return 0u;
    if (op == CF_RESERVE && s->slot.gen == UINT32_MAX) return 0u;
    if (op == CF_BORROW && s->slot.seq == UINT32_MAX) return 0u;

    const uint32_t phase = lease_phase(mode);
    const uint32_t used = phase == CF_FREE ? 0u : op == CF_RESERVE ? 4u : s->slot.used;
    const uint32_t gen = op == CF_RESERVE ? s->slot.gen + 1u : s->slot.gen;
    const uint32_t seq = op == CF_RESERVE ? 0u : op == CF_BORROW ? s->slot.seq + 1u : s->slot.seq;
    const uint32_t boot = k == 9 ? s->boot + 1u : s->boot;
    /* No observer or failure between these stores. Publish on return. */
    s->mode = mode;
    s->boot = boot;
    s->slot.phase = phase;
    s->slot.gen = gen;
    s->slot.seq = seq;
    s->slot.used = used;
    return 1u;
}
