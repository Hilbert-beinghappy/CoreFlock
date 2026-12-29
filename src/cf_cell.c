// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_cell.h"

/*@ requires \valid(c) && \valid(readback);
    requires \separated(c,readback);
    requires \initialized(c) && \initialized(readback);
    requires *readback == 4294967295;
    assigns *c, *readback;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==>
        (((op == 0 && e.index == 0 && (e.kind != 8 || \old(c->wiped) == 1)) &&
          cf_tag(\old(c->slot.gen),\old(c->slot.seq),e.kind,e.gen,e.seq,e.value) &&
          cf_route(\old(c->slot.phase),e.kind) != \old(c->slot.phase)) ||
         (op == 1 && cf_bytes_allow(\old(c->slot.phase),\old(c->slot.gen),
          \old(c->slot.seq),\old(c->slot.used),e.kind,e.gen,e.seq,e.index,e.value)));
    ensures c->slot.phase == (\result == 1 && op == 0 ? cf_route(\old(c->slot.phase),e.kind) : \old(c->slot.phase));
    ensures c->slot.gen == (\result == 1 && op == 0 ? e.gen : \old(c->slot.gen));
    ensures c->slot.seq == (\result == 1 && op == 0 ? e.seq : \old(c->slot.seq));
    ensures c->slot.used == (\result == 1 && op == 0 ? (c->slot.phase == 0 ? 0 : (e.kind == 0 ? e.value : \old(c->slot.used))) : \old(c->slot.used));
    ensures c->payload.b0 == (op == 1 ? cf_bytes_out(\result,e.kind,e.index,e.value,0,\old(c->payload.b0)) : \old(c->payload.b0));
    ensures c->payload.b1 == (op == 1 ? cf_bytes_out(\result,e.kind,e.index,e.value,1,\old(c->payload.b1)) : \old(c->payload.b1));
    ensures c->payload.b2 == (op == 1 ? cf_bytes_out(\result,e.kind,e.index,e.value,2,\old(c->payload.b2)) : \old(c->payload.b2));
    ensures c->payload.b3 == (op == 1 ? cf_bytes_out(\result,e.kind,e.index,e.value,3,\old(c->payload.b3)) : \old(c->payload.b3));
    ensures c->wiped == (\result == 1 && op == 0 ? 0 :
        (\result == 1 && op == 1 && e.kind == 2 ? 1 : \old(c->wiped)));
    ensures *readback == (\result == 1 && op == 1 && e.kind == 0 ?
        cf_bytes_get(e.index,\old(c->payload.b0),\old(c->payload.b1),
                     \old(c->payload.b2),\old(c->payload.b3)) : \old(*readback));
    behavior blocked:
        assumes !(op == 0 && e.index == 0 && (e.kind != 8 || c->wiped == 1)) && op != 1;
        assigns \nothing;
    behavior control:
        assumes (op == 0 && e.index == 0 && (e.kind != 8 || c->wiped == 1));
        assigns c->slot, c->wiped;
    behavior data:
        assumes op == 1;
        assigns c->payload, c->wiped, *readback;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_cell_step(struct cf_cell *c, uint32_t op, struct cf_request e, uint32_t *readback)
{
    if (op == CF_CONTROL) {
        if (e.index != 0 || (e.kind == CF_CLEARED && c->wiped != 1)) return 0u;
        const struct cf_event event = {e.kind, e.gen, e.seq, e.value};
        const uint32_t ok = cf_step(&c->slot, event);
        /* Even re-isolation invalidates a previous wipe receipt. */
        if (ok) c->wiped = 0u;
        return ok;
    }
    if (op == CF_DATA) {
        const uint32_t ok = cf_access(c->slot, &c->payload, e.kind, e.gen, e.seq,
                                      e.index, e.value, readback);
        if (ok && e.kind == CF_WIPE) c->wiped = 1u;
        return ok;
    }
    return 0u;
}
