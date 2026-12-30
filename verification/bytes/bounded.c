/* M1.4, one serialized cf_access call. No assumption on a uint32_t input. */
#include "cf_bytes.h"
#include <stddef.h>
#include <stdint.h>

struct guards {
    struct cf_payload payload[3];
    uint32_t result[3];
};

_Static_assert(sizeof(struct cf_payload) == 4 && offsetof(struct cf_payload, b0) == 0 &&
               offsetof(struct cf_payload, b1) == 1 && offsetof(struct cf_payload, b2) == 2 &&
               offsetof(struct cf_payload, b3) == 3, "payload layout");
_Static_assert(sizeof(struct guards) == 24 && _Alignof(struct guards) >= 4,
               "center payload has 4-byte alignment and two distinct neighbors");

static _Bool same(struct cf_payload a, struct cf_payload b)
{
    return a.b0 == b.b0 && a.b1 == b.b1 && a.b2 == b.b2 && a.b3 == b.b3;
}

void bytes_step(void)
{
    struct guards box;
    struct cf_slot s;
    uint32_t k, gen, seq, index, value;
    __CPROVER_havoc_object(&box);
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&k);
    __CPROVER_havoc_object(&gen);
    __CPROVER_havoc_object(&seq);
    __CPROVER_havoc_object(&index);
    __CPROVER_havoc_object(&value);
    const struct guards old = box;
    const struct cf_payload before = old.payload[1], zero = {0};
    const uint32_t bytes[4] = {before.b0, before.b1, before.b2, before.b3};
    const _Bool tag = gen == s.gen && seq == s.seq;
    const _Bool live = s.phase == 3 && index < s.used && index < 4;
    const _Bool read = tag && live && k == 0 && value == 0;
    const _Bool write = tag && live && k == 1 && value < 256;
    const _Bool erase = tag && s.phase == 4 && k == 2 && index == 0 && value == 0;
    const uint32_t ok = cf_access(s, &box.payload[1], k, gen, seq, index, value, &box.result[1]);
    const struct cf_payload p = box.payload[1];
    const uint32_t result = box.result[1];

    __CPROVER_assert(ok == (read || write || erase), "bytes.decision");
    __CPROVER_assert(same(old.payload[0], box.payload[0]), "bytes.left");
    __CPROVER_assert(same(old.payload[2], box.payload[2]), "bytes.right");
    __CPROVER_assert(old.result[0] == box.result[0] && old.result[2] == box.result[2],
                     "bytes.readback-neighbors");
    __CPROVER_assert(result == (read ? bytes[index] : old.result[1]), "bytes.readback");

    /* Seven disjoint effects: refusal, read, four writes, whole-slot erase. */
    __CPROVER_assert(ok || (same(p, before) && result == old.result[1]), "frame.refusal");
    __CPROVER_assert(!read || (same(p, before) && result <= 255), "frame.read");
    __CPROVER_assert(!write || index != 0 || (p.b0 == value && p.b1 == before.b1 &&
                     p.b2 == before.b2 && p.b3 == before.b3), "frame.write0");
    __CPROVER_assert(!write || index != 1 || (p.b0 == before.b0 && p.b1 == value &&
                     p.b2 == before.b2 && p.b3 == before.b3), "frame.write1");
    __CPROVER_assert(!write || index != 2 || (p.b0 == before.b0 && p.b1 == before.b1 &&
                     p.b2 == value && p.b3 == before.b3), "frame.write2");
    __CPROVER_assert(!write || index != 3 || (p.b0 == before.b0 && p.b1 == before.b1 &&
                     p.b2 == before.b2 && p.b3 == value), "frame.write3");
    __CPROVER_assert(!erase || same(p, zero), "frame.erase");

#ifdef WITNESSES
    __CPROVER_cover(ok && read && index == 0 && result == 0 && old.result[1] == UINT32_MAX);
    __CPROVER_cover(ok && read && index == 1 && result != old.result[1]);
    __CPROVER_cover(ok && read && index == 2 && s.used == 3 && result == 255);
    __CPROVER_cover(ok && read && index == 3 && s.used == 4 && result == 255);
    __CPROVER_cover(ok && write && index == 0 && value == 0 && before.b0 != 0);
    __CPROVER_cover(ok && write && index == 1 && value != before.b1);
    __CPROVER_cover(ok && write && index == 2 && value != before.b2);
    __CPROVER_cover(ok && write && index == 3 && s.used == 4 && value == 255 && before.b3 != 255);
    __CPROVER_cover(ok && write && same(p, before));
    __CPROVER_cover(ok && erase && same(before, zero));
    __CPROVER_cover(ok && erase && s.used == 1 && before.b1 && before.b2 && before.b3 &&
                    same(p, zero) && !same(old.payload[0], zero) && !same(old.payload[2], zero));
    __CPROVER_cover(ok && erase && s.used == 4 && gen == UINT32_MAX && seq == UINT32_MAX);
    __CPROVER_cover(!ok && tag && s.phase == 3 && s.used == 3 && index == 3 && k == 0 && value == 0);
    __CPROVER_cover(!ok && tag && s.phase == 3 && s.used == 3 && index == 3 && k == 1 && value == 1);
    __CPROVER_cover(!ok && tag && s.phase == 3 && s.used == UINT32_MAX &&
                    index == 4 && k == 1 && value == 255);
    __CPROVER_cover(!ok && tag && s.phase == 3 && s.used == 4 &&
                    index == UINT32_MAX && k == 0 && value == 0);
    __CPROVER_cover(!ok && tag && live && k == 1 && value == 256);
    __CPROVER_cover(!ok && tag && live && k == 1 && value == UINT32_MAX);
    __CPROVER_cover(!ok && live && gen < s.gen && seq == s.seq && k == 0 && value == 0);
    __CPROVER_cover(!ok && live && gen == s.gen && seq < s.seq && k == 1 && value == 1);
    __CPROVER_cover(!ok && tag && s.phase == 5 && k == 2 && index == 0 && value == 0);
    __CPROVER_cover(!ok && tag && s.phase == 6 && k == 2 && index == 0 && value == 0);
    __CPROVER_cover(!ok && s.phase == 4 && gen < s.gen && seq == s.seq &&
                    k == 2 && index == 0 && value == 0);
    __CPROVER_cover(!ok && s.phase == 4 && gen == s.gen && seq < s.seq &&
                    k == 2 && index == 0 && value == 0);
    __CPROVER_cover(!ok && tag && live && k == UINT32_MAX && value == 0);
    __CPROVER_cover(!ok && tag && live && k == 0 && value == 1);
    __CPROVER_cover(!ok && tag && s.phase == 4 && k == 2 && index == 1 && value == 0);
    __CPROVER_cover(!ok && tag && s.phase == 4 && k == 2 && index == 0 && value == 1);
    __CPROVER_cover(!ok && tag && s.phase == 5 && s.used == 1 && k == 0 && index == 0 && value == 0);
    __CPROVER_cover(!ok && tag && s.phase == UINT32_MAX && s.used == 4 &&
                    k == 1 && index == 0 && value == 1);
#endif
}
