// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_pace.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX && sizeof(struct cf_pace) == 8 &&
               _Alignof(struct cf_pace) == 4 && offsetof(struct cf_pace, data) == 4, "pace ABI");
_Static_assert(_Generic(&cf_permit, unsigned (*)(struct cf_pace *, unsigned, unsigned,
                unsigned, unsigned): 1, default: 0), "permit signature");

static int read_row(unsigned row[6])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 6; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 5) {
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
        unsigned row[6];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        struct cf_pace s = {row[0], row[1]};
        const unsigned code = cf_permit(&s, row[2], row[3], row[4], row[5]);
        printf("%u %u %u\n", code, s.ctrl, s.data);
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
