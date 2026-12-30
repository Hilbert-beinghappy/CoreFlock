// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_hello.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_hello) == 88 && _Alignof(struct cf_hello) == 4 &&
               offsetof(struct cf_hello, version) == 40 && offsetof(struct cf_hello, rx_policy) == 84,
               "hello ABI");
_Static_assert(_Generic(&cf_hello_ready, unsigned (*)(struct cf_hello): 1,
                        default: 0), "hello signature");

static int read_row(unsigned row[22])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 22; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 21) {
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
        unsigned row[22];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_hello s = {
            row[0],row[1],row[2],row[3],row[4],row[5],row[6], row[7],row[8],row[9],
            row[10],row[11],row[12],row[13],row[14],row[15],row[16],row[17],row[18],row[19],
            row[20],row[21]
        };
        if (printf("%u\n", cf_hello_ready(s)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
