// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_lane.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(uint32_t) == 4, "lane ABI");
_Static_assert(_Generic(&cf_lane, uint32_t (*)(uint32_t,uint32_t,uint32_t,uint32_t,uint32_t,uint32_t,uint32_t,uint32_t): 1,
                        default: 0), "lane signature");

static int read_row(uint32_t row[8])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 8; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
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
        uint32_t v[8];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        if (printf("%" PRIu32 "\n",cf_lane(v[0],v[1],v[2],v[3],v[4],v[5],v[6],v[7])) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
