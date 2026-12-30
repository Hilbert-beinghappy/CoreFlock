#include "cf_slot.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_slot) == 16 && offsetof(struct cf_slot, phase) == 0 &&
               offsetof(struct cf_slot, gen) == 4 && offsetof(struct cf_slot, seq) == 8 &&
               offsetof(struct cf_slot, used) == 12, "slot ABI");
_Static_assert(sizeof(struct cf_event) == 16 && offsetof(struct cf_event, kind) == 0 &&
               offsetof(struct cf_event, gen) == 4 && offsetof(struct cf_event, seq) == 8 &&
               offsetof(struct cf_event, size) == 12, "event ABI");

/* Parse unsigned decimal without a narrowing conversion or partial records. */
static int read_row(uint32_t row[5])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 5; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 4) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    return !ferror(stdin) && (c == '\n' || c == EOF) ? 1 : -1;
}

/* Reach both finite-width boundaries without replaying billions of steps. */
static int limits_ok(void)
{
    struct cf_slot s = {0, UINT32_MAX - 1u, 9, 0};
    const struct cf_slot last = {1, UINT32_MAX, 0, 4};
    const struct cf_slot exhausted = {0, UINT32_MAX, 0, 0};
    if (cf_step(&s, (struct cf_event){0, UINT32_MAX, 0, 4}) != 1 ||
        memcmp(&s, &last, sizeof s) != 0 ||
        cf_step(&s, (struct cf_event){2, UINT32_MAX, 0, 0}) != 1 ||
        cf_step(&s, (struct cf_event){0, 0, 0, 1}) != 0 ||
        memcmp(&s, &exhausted, sizeof s) != 0) return 0;
    s = (struct cf_slot){2, 1, UINT32_MAX - 1u, 1};
    const struct cf_slot idle = {2, 1, UINT32_MAX, 1};
    return cf_step(&s, (struct cf_event){4, 1, UINT32_MAX, 0}) == 1 &&
           cf_step(&s, (struct cf_event){5, 1, UINT32_MAX, 0}) == 1 &&
           cf_step(&s, (struct cf_event){4, 1, 0, 0}) == 0 &&
           memcmp(&s, &idle, sizeof s) == 0;
}

static int replay(struct cf_slot pool[2], const uint32_t row[5])
{
    static const unsigned bucket[] = {0, 1, 2, 2, 3, 3, 4};
    unsigned bytes[5] = {0};
    const uint32_t i = row[0];
    uint32_t ok = 0;
    if (i < 2) {
        const struct cf_slot before = pool[i], neighbor = pool[1u - i];
        ok = cf_step(&pool[i], (struct cf_event){row[1], row[2], row[3], row[4]});
        if (ok > 1 || (ok == 0) != (memcmp(&pool[i], &before, sizeof before) == 0) ||
            memcmp(&pool[1u - i], &neighbor, sizeof neighbor) != 0) return 0;
    }
    if (printf("%" PRIu32, ok) < 0) return 0;
    for (size_t j = 0; j < 2; ++j) {
        const struct cf_slot s = pool[j];
        if (s.phase > 6 || s.used > 4 || (s.phase == 0) != (s.used == 0) ||
            (s.phase != 0 && s.gen == 0) || (s.phase == 1 && s.seq != 0) ||
            ((s.phase == 3 || s.phase == 5) && s.seq == 0)) return 0;
        bytes[bucket[s.phase]] += 4;
        if (printf(" %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32,
                   s.phase, s.gen, s.seq, s.used) < 0) return 0;
    }
    return printf(" %u %u %u %u %u\n", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4]) > 0;
}

int main(void)
{
    struct cf_slot pool[2] = {{0}};
    uint32_t row[5];
    size_t count = 0;
    int status;
    if (!limits_ok()) {
        fputs("counter boundary test failed\n", stderr);
        return 1;
    }
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(pool, row)) {
            fprintf(stderr, "invalid transition or write failure at row %zu\n", count);
            return 1;
        }
    }
    if (status < 0 || count == 0) {
        fprintf(stderr, "invalid input at row %zu\n", count + 1);
        return 2;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
