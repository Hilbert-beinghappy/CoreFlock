#define SWAP_CHECK
#include "../../tests/swap/replay.c"
#include <assert.h>


void check_swap(void)
{
    struct pool s;
    __CPROVER_havoc_object(&s);
    __CPROVER_assume(s.rev <= 1 && s.frozen <= 1);
    struct pool t = s;
    unsigned op, b, id, e;
    __CPROVER_havoc_object(&op);
    __CPROVER_havoc_object(&b);
    __CPROVER_havoc_object(&id);
    __CPROVER_havoc_object(&e);
    const unsigned r = apply(&t, op, b, id, e);
    assert(r <= 2);
    if (s.frozen || b != s.boot || e != 1) assert(r == 0);
    if (r != 1) assert(memcmp(&s, &t, sizeof s) == 0);
    if (op == 12 && s.phase >= 6) assert(r == 0);
    if (r == 1 && op == 11)
        assert(s.phase == 10 || (s.phase >= 21 && s.phase <= 25));
    if (t.rev != s.rev) assert(op == 8 && s.phase == 7 && t.phase == 8);
    assert(word(t.data[t.rev ? 5 : 0]) == word(s.data[s.rev ? 5 : 0]));
    assert(word(t.data[t.rev ? 2 : 3]) == word(s.data[s.rev ? 2 : 3]));
    assert(word(t.data[1]) == word(s.data[1]));
    assert(word(t.data[4]) == word(s.data[4]));
    for (unsigned k = 0; k < 6; ++k) assert(t.gen[k] >= s.gen[k]);
    assert(t.id >= s.id && t.boot >= s.boot);
}
