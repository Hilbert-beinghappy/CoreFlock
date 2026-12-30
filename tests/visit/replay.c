// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_visit.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(uint32_t) == 4, "visit ABI");
_Static_assert(_Generic(&cf_visit, uint32_t (*)(uint32_t,uint32_t,uint32_t,uint32_t): 1,
                        default: 0), "visit signature");

static int covers(uint32_t n, uint32_t pass)
{
    unsigned char seen[3072] = {0};
    for (uint32_t i=0; i<n; ++i) {
        for (uint32_t s=0; s<2; ++s) {
            uint32_t b = cf_visit(n,pass,s,i);
            if (b >= 2*n || seen[b] || (b < n) != (pass == s+1)) return 0;
            seen[b] = 1;
        }
    }
    for (uint32_t i=0; i<2*n; ++i) if (!seen[i]) return 0;
    return 1;
}

static int read_row(uint32_t row[4])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 4; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 3) {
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
        uint32_t v[4];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        if (printf("%" PRIu32 "\n",cf_visit(v[0],v[1],v[2],v[3])) < 0) return 1;
    }
    for (uint32_t pass=1; pass<=2; ++pass)
        if (!covers(384,pass) || !covers(1536,pass)) return 3;
    return ferror(stdout) || fflush(stdout) != 0;
}
