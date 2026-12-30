#define VIEWS_CHECK
#include "../../tests/views/replay.c"
#include <assert.h>

void check_views(void)
{
    struct state s;
    unsigned row[8];
    __CPROVER_havoc_object(&s);
    __CPROVER_havoc_object(&row);
    __CPROVER_assume(s.live <= 1 && s.w.mode <= 2 && s.w.done <= 16);
    for (unsigned side=0; side<2; ++side) {
        const unsigned a = s.block[2*side].slot, b = s.block[2*side+1].slot;
        const unsigned c = s.spare[side];
        __CPROVER_assume(a/3 == side && b/3 == side && c/3 == side);
        __CPROVER_assume(a != b && a != c && b != c);
    }
    if (s.w.mode) {
        __CPROVER_assume(s.w.id > 0 && s.w.id <= s.last && s.w.off < 16);
        __CPROVER_assume(s.w.len > 0 && s.w.len <= 16u-s.w.off);
        if (s.w.mode == 1) {
            const struct block b = s.block[s.w.off/4];
            __CPROVER_assume(!held(b) && b.ver != UINT_MAX);
        }
    }
    const struct state old = s;
    struct result r;
    const unsigned status = apply(&s,row,&r);
    assert(status <= 8);
    assert(s.last >= old.last);
    if (status) {
        assert(!r.k && !r.read);
        assert(memcmp(&old,&s,sizeof s) == 0);
    }
    if (r.k) {
        assert(r.k <= row[3] && row[2]%4+r.k <= 4);
        assert(row[2] < 16 && row[3] <= 16u-row[2]);
    }
    if (!status && row[0] == 2 && row[3]) {
        assert(s.w.mode == 1 && s.w.id == row[1]);
        assert(!held(old.block[row[2]/4]));
        assert(memcmp(old.block,s.block,sizeof s.block) == 0);
    }
    for (unsigned j=0; j<4; ++j) {
        assert(s.block[j].slot/3 == j/2);
        assert(s.block[j].slot != s.spare[j/2]);
        assert(!held(s.block[j]) || !writing(&s,j));
    }
}
