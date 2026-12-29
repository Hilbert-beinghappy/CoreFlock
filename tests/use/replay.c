#include "cf_use.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_slot) == 16 && offsetof(struct cf_slot, phase) == 0 &&
               offsetof(struct cf_slot, gen) == 4 && offsetof(struct cf_slot, seq) == 8 &&
               offsetof(struct cf_slot, used) == 12, "slot ABI");
_Static_assert(sizeof(struct cf_evidence) == 32 && offsetof(struct cf_evidence, slot) == 0 &&
               offsetof(struct cf_evidence, owner) == 4 && offsetof(struct cf_evidence, gen) == 8 &&
               offsetof(struct cf_evidence, revision) == 12 &&
               offsetof(struct cf_evidence, used) == 16 && offsetof(struct cf_evidence, until) == 20 &&
               offsetof(struct cf_evidence, grant) == 24 && offsetof(struct cf_evidence, holder) == 28,
               "evidence ABI");

struct observation {
    struct cf_slot slot;
    uint32_t code, offset, before, after;
    unsigned bytes[5];
};

static int read_row(uint32_t row[16])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 16; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 15) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    if (row[0] > 6 || row[3] > 4 || (row[0] == 0) != (row[3] == 0) ||
        (row[0] != 0 && row[1] == 0)) return -1;
    return 1;
}

/* Inventory reads the independent evidence and actual phase, never the verdict.
 * Missing evidence is unknown, not a number to add to the charged bytes. */
static int bound(const uint32_t row[16], struct cf_slot s)
{
    return row[4] < 2 && row[5] != 0 && row[6] != 0 && row[8] == row[4] &&
           row[9] == row[5] && row[10] == s.gen && row[11] == row[6];
}

static uint32_t waste(const uint32_t row[16], struct cf_slot s)
{
    if (s.phase != 2 && s.phase != 3) return 0;
    if (!bound(row, s) || row[12] != s.used || row[14] > 1 || row[15] > 2) return UINT32_MAX;
    return row[14] == 1 && row[15] == 1 && row[7] < row[13] ? 0u : 4u;
}

static int observe(const uint32_t row[16], struct observation *out)
{
    static const unsigned bucket[] = {0, 1, 2, 2, 3, 3, 4};
    struct cf_slot s = {row[0], row[1], row[2], row[3]};
    const struct cf_evidence e = {row[8], row[9], row[10], row[11],
                                  row[12], row[13], row[14], row[15]};
    const uint32_t before = waste(row, s);
    uint32_t expected = 0, phase = s.phase;
    if ((s.phase == 2 || s.phase == 3) && bound(row, s)) {
        if (before == UINT32_MAX) {
            expected = 7;
            phase = 6;
        } else if (before == 4) {
            expected = 6;
            phase = s.phase + 2u;
        } else expected = 1;
    }

    const uint32_t code = cf_use(s, row[4], row[5], row[6], row[7], e);
    if (code != expected) return 0;
    if (code == 6 || code == 7) {
        if (cf_step(&s, (struct cf_event){code, s.gen, s.seq, 0}) != 1) return 0;
    }
    if (s.phase != phase || s.gen != row[1] || s.seq != row[2] || s.used != row[3]) return 0;
    const uint32_t after = waste(row, s);
    if (after != (code == 0 ? before : 0u)) return 0;
    *out = (struct observation){
        .slot = s, .code = code, .offset = before == 4 ? 4u * row[4] : UINT32_MAX,
        .before = before, .after = after
    };
    out->bytes[bucket[s.phase]] = 4;
    return 1;
}

/* A balanced 8-byte ledger alone misses the expired purpose on the left.
 * Both slots have identical generation, sequence, size and absolute deadline. */
static int cold_pair(void)
{
    const uint32_t left[16]  = {2,17,3,4, 0,31,5,20, 0,31,17,5,4,100,1,0};
    const uint32_t right[16] = {2,17,3,4, 1,32,5,20, 1,32,17,5,4,100,1,1};
    struct observation a, b;
    if (!observe(left, &a) || !observe(right, &b)) return 0;
    return a.before == 4 && a.offset == 0 && b.before == 0 && b.offset == UINT32_MAX &&
           a.after == 0 && b.after == 0 && a.code == 6 && b.code == 1 &&
           a.bytes[3] == 4 && b.bytes[2] == 4 && a.bytes[0] == 0 && b.bytes[0] == 0;
}

static int replay(const uint32_t row[16])
{
    struct observation r;
    if (!observe(row, &r)) return 0;
    return printf("%" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32
                  " %" PRIu32 " %" PRIu32 " %" PRIu32 " %u %u %u %u %u\n",
                  r.code, r.slot.phase, r.slot.gen, r.slot.seq, r.slot.used,
                  r.offset, r.before, r.after, r.bytes[0], r.bytes[1],
                  r.bytes[2], r.bytes[3], r.bytes[4]) > 0;
}

int main(void)
{
    uint32_t row[16];
    size_t count = 0;
    int status;
    if (!cold_pair()) {
        fputs("missed reclamation or cold retention check failed\n", stderr);
        return 1;
    }
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(row)) {
            fprintf(stderr, "invalid decision or write failure at row %zu\n", count);
            return 1;
        }
    }
    if (status < 0 || count == 0) {
        fprintf(stderr, "invalid input at row %zu\n", count + 1);
        return 2;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
