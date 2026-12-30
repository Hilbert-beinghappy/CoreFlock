// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_service.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_service) == 32 && _Alignof(struct cf_service) == 4 &&
               offsetof(struct cf_service, observed) == 12 && offsetof(struct cf_service, evidence) == 28,
               "service ABI");
_Static_assert(_Generic(&cf_service_step, unsigned (*)(struct cf_service): 1,
                        default: 0), "service signature");

static int read_row(unsigned row[8])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 8; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 7) {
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
        unsigned row[8];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_service s = {
            row[0],row[1],row[2],row[3],row[4],row[5],row[6], row[7]
        };
        if (printf("%u\n", cf_service_step(s)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
