// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_admission.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(struct cf_admission) == 160 &&
               _Alignof(struct cf_admission) == 8, "admission ABI");
_Static_assert(_Generic(&cf_admit, uint32_t (*)(struct cf_admission): 1,
                        default: 0), "admission signature");
#define WORD(x, i) _Static_assert(offsetof(struct cf_admission, x) == (i) * 8 && \
    _Generic(((struct cf_admission *)0)->x, uint64_t: 1, default: 0), #x)
WORD(actor, 0); WORD(session, 1); WORD(claimed, 2); WORD(now, 3); WORD(expiry, 4);
WORD(policy, 5); WORD(revision, 6); WORD(approved, 7); WORD(image, 8); WORD(changes, 9);
WORD(origin, 10); WORD(target, 11); WORD(input, 12); WORD(ancestors, 13); WORD(output, 14);
WORD(ceiling, 15); WORD(used, 16); WORD(bytes, 17); WORD(live, 18); WORD(authorized, 19);

static int read_row(uint64_t row[20])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 20; ++i) {
        uint64_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint64_t digit = (uint64_t)(c - '0');
            if (value > (UINT64_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 19) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    return 1;
}

int main(void)
{
    for (unsigned i = 1; ; ++i) {
        uint64_t v[20];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_admission s = {
            v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9],
            v[10], v[11], v[12], v[13], v[14], v[15], v[16], v[17], v[18], v[19]
        };
        if (printf("%" PRIu32 "\n", cf_admit(s)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
