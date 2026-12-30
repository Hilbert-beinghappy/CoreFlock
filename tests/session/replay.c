// SPDX-License-Identifier: AGPL-3.0-only
#include "binding.h"
#include <stdio.h>

static int print_record(struct record m)
{
    for (unsigned i = 0; i < 12; ++i) {
        const struct cf_octets v = m.field[i];
        if (printf("%u %u %u %u%c", (unsigned)v.a, (unsigned)v.b, (unsigned)v.c,
                   (unsigned)v.d, i == 11 ? '\n' : ' ') < 0) return 1;
    }
    return 0;
}

int main(void)
{
    struct cf_pair a = {
        1,2,11,3,4,5,6,0,7200000,0,
        1,2,11,3,4,5,6,1,20,31, 1,2,11,3,4,5,6,2,21,31
    };
    const struct cf_pair b = {.here=2,.peer=1,.job=11,.attempt=3,.boot=5,.remote=4,.generation=6};
    const struct record h1 = emit_record(a,7,1,1), h2 = emit_record(a,7,1,2);
    const struct record c = emit_record(b,7,2,1), d = emit_record(b,7,2,2);
    uint32_t trace[12] = {
        receive_record(b,7,1,1,h1), receive_record(b,7,1,2,h2),
        accept_records(a,7,2,c,d), accept_records(a,7,2,c,c),
        accept_records(a,7,2,c,emit_record(b,7,1,2))
    };
    const unsigned fields[] = {10,11,9,6,7};
    const uint32_t values[] = {5,6,3,10,2};
    for (unsigned i = 0; i < 5; ++i) {
        struct record wrong = d;
        wrong.field[fields[i]] = cf_encode32(values[i]);
        trace[5+i] = accept_records(a,7,2,c,wrong);
    }
    a.stop = 1;
    trace[10] = accept_records(a,7,2,c,d);
    a.stop = 0;
    a.tick = a.expiry;
    trace[11] = accept_records(a,7,2,c,d);
    for (unsigned i = 0; i < 12; ++i)
        if (printf("%u\n", (unsigned)trace[i]) < 0) return 1;
    return print_record(h1) || print_record(h2) || print_record(c) || print_record(d) ||
           fflush(stdout) != 0;
}
