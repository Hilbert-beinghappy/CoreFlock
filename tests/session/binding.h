// SPDX-License-Identifier: AGPL-3.0-only
#ifndef TEST_SESSION_BINDING_H
#define TEST_SESSION_BINDING_H
#include "cf_hello.h"
#include "cf_octets.h"
#include "cf_pair.h"

struct record { struct cf_octets field[12]; };
_Static_assert(sizeof(struct record) == 48, "wire size");

static struct record emit_record(struct cf_pair v, uint32_t policy, uint32_t kind, uint32_t lane)
{
    return (struct record){{
        cf_encode32(1), cf_encode32(7), cf_encode32(kind), cf_encode32(lane),
        cf_encode32(v.here), cf_encode32(v.peer), cf_encode32(v.job), cf_encode32(v.attempt),
        cf_encode32(v.boot), cf_encode32(v.remote), cf_encode32(v.generation), cf_encode32(policy)
    }};
}

static uint32_t receive_record(struct cf_pair v, uint32_t policy, uint32_t kind,
                               uint32_t lane, struct record m)
{
    return cf_hello_ready((struct cf_hello){
        kind, lane, v.here, v.peer, v.job, v.attempt, v.boot, v.remote, v.generation, policy,
        cf_decode32(m.field[0]), cf_decode32(m.field[1]), cf_decode32(m.field[2]),
        cf_decode32(m.field[3]), cf_decode32(m.field[4]), cf_decode32(m.field[5]),
        cf_decode32(m.field[6]), cf_decode32(m.field[7]), cf_decode32(m.field[8]),
        cf_decode32(m.field[9]), cf_decode32(m.field[10]), cf_decode32(m.field[11])
    });
}

static uint32_t accept_records(struct cf_pair v, uint32_t policy, uint32_t kind,
                               struct record control, struct record data)
{
    return cf_pair_ready(v) && receive_record(v, policy, kind, 1, control) &&
           receive_record(v, policy, kind, 2, data);
}
#endif
