// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_authority.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(uint32_t) == 4, "authority ABI");
_Static_assert(_Generic(&cf_authority, uint32_t (*)(uint32_t,uint32_t,uint32_t,uint32_t,uint32_t,uint32_t): 1,
                        default: 0), "authority signature");

static int read_row(uint32_t row[6])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 6; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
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
        uint32_t v[6];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        if (printf("%" PRIu32 "\n",cf_authority(v[0],v[1],v[2],v[3],v[4],v[5])) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
