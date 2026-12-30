// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_pair.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_pair) == 120 && _Alignof(struct cf_pair) == 4 &&
               offsetof(struct cf_pair, ctrl_here) == 40 && offsetof(struct cf_pair, data_here) == 80,
               "pair ABI");
_Static_assert(_Generic(&cf_pair_ready, unsigned (*)(struct cf_pair): 1,
                        default: 0), "pair signature");

static int read_row(unsigned row[30])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 30; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 29) {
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
        unsigned row[30];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_pair s = {
            row[0],row[1],row[2],row[3],row[4],row[5],row[6], row[7],row[8],row[9],
            row[10],row[11],row[12],row[13],row[14],row[15],row[16],row[17],row[18],row[19],
            row[20],row[21],row[22],row[23],row[24],row[25],row[26],row[27],row[28],row[29]
        };
        if (printf("%u\n", cf_pair_ready(s)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
