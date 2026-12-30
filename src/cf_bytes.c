// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_bytes.h"

/*@ predicate cf_bytes_allow(integer phase, integer g, integer n, integer used,
                             integer k, integer gen, integer seq, integer index, integer value) =
        ((gen == g) && ((seq == n) && (((phase == 3) && ((index < used) && ((index < 4) && (((k == 0) && (value == 0)) || ((k == 1) && (value <= 255)))))) || ((phase == 4) && ((k == 2) && ((index == 0) && (value == 0)))))));
    logic integer cf_bytes_out(integer ok, integer k, integer index, integer value,
                               integer i, integer prior) =
        ok == 1 && k == 2 ? 0 : (ok == 1 && k == 1 && index == i ? value : prior);
    logic integer cf_bytes_get(integer index, integer b0, integer b1, integer b2, integer b3) =
        index == 0 ? b0 : (index == 1 ? b1 : (index == 2 ? b2 : b3));
*/
/*@ requires \valid(p) && \valid(readback);
    requires \separated(p,readback);
    requires \initialized(p) && \initialized(readback);
    assigns *p, *readback;
    ensures \result == 0 || \result == 1;
    ensures (\result == 1) <==> cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value);
    ensures p->b0 == cf_bytes_out(\result,k,index,value,0,\old(p->b0));
    ensures p->b1 == cf_bytes_out(\result,k,index,value,1,\old(p->b1));
    ensures p->b2 == cf_bytes_out(\result,k,index,value,2,\old(p->b2));
    ensures p->b3 == cf_bytes_out(\result,k,index,value,3,\old(p->b3));
    ensures *readback == (\result == 1 && k == 0 ?
        cf_bytes_get(index,\old(p->b0),\old(p->b1),\old(p->b2),\old(p->b3)) : \old(*readback));
    behavior denied:
        assumes !cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value);
        assigns \nothing;
    behavior fetch:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 0;
        assigns *readback;
    behavior store_b0:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 1 && index == 0;
        assigns p->b0;
    behavior store_b1:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 1 && index == 1;
        assigns p->b1;
    behavior store_b2:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 1 && index == 2;
        assigns p->b2;
    behavior store_b3:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 1 && index == 3;
        assigns p->b3;
    behavior erase:
        assumes cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value) && k == 2;
        assigns *p;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_access(struct cf_slot s, struct cf_payload *p, uint32_t k,
                   uint32_t gen, uint32_t seq, uint32_t index,
                   uint32_t value, uint32_t *readback)
{
    if (gen != s.gen || seq != s.seq) return 0u;
    if (k == CF_WIPE) {
        if (s.phase != CF_DRAIN || index != 0 || value != 0) return 0u;
        p->b0 = 0;
        p->b1 = 0;
        p->b2 = 0;
        p->b3 = 0;
        return 1u;
    }
    if (s.phase != CF_BUSY || index >= s.used || index >= 4 ||
        k > CF_WRITE || (k == CF_READ && value != 0) || value > UINT8_MAX) return 0u;
    if (k == CF_READ) {
        *readback = index == 0 ? p->b0 : index == 1 ? p->b1 : index == 2 ? p->b2 : p->b3;
        return 1u;
    }
    switch (index) {
    case 0: p->b0 = (uint8_t)value; break;
    case 1: p->b1 = (uint8_t)value; break;
    case 2: p->b2 = (uint8_t)value; break;
    default: p->b3 = (uint8_t)value; break;
    }
    return 1u;
}
