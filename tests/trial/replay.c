// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_trial.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX, "trial ABI");
_Static_assert(_Generic(&cf_trial, unsigned (*)(unsigned, unsigned, unsigned): 1,
                        default: 0), "trial signature");
_Static_assert(CF_END == 0 && CF_MAP == 1 && CF_PROTECT == 2 && CF_TOUCH == 3 &&
               CF_LOCK == 4 && CF_SAMPLE == 5 && CF_UNLOCK == 6 && CF_UNMAP == 7,
               "trial order");

static int read_row(unsigned row[3])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 3; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 2) {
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
        unsigned row[3];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        if (printf("%u\n", cf_trial(row[0], row[1], row[2])) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
