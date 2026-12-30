// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_site.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_site) == 48 && _Alignof(struct cf_site) == 4 &&
               offsetof(struct cf_site, seen_host) == 20 && offsetof(struct cf_site, trusted) == 44,
               "site ABI");
_Static_assert(_Generic(&cf_site_distinct, unsigned (*)(struct cf_site, struct cf_site): 1,
                        default: 0), "site signature");

static int read_row(unsigned row[24])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 24; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 23) {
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
        unsigned row[24];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_site a = {
            row[0],row[1],row[2],row[3],row[4],row[5],row[6],row[7],row[8],row[9],row[10],row[11]
        };
        const struct cf_site b = {
            row[12],row[13],row[14],row[15],row[16],row[17],row[18],row[19],row[20],row[21],row[22],row[23]
        };
        if (printf("%u\n", cf_site_distinct(a,b)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
