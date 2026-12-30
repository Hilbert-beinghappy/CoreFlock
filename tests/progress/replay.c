// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_visit.h"
#include "cf_progress.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(struct cf_progress_record) == 32, "progress ABI");
_Static_assert(_Generic(&cf_progress, uint32_t (*)(uint32_t,uint32_t,uint32_t,
               struct cf_progress_record): 1, default: 0), "progress signature");

static int covers(uint32_t n)
{
    uint32_t c = 1;
    for (uint32_t pass=1; pass<=2; ++pass) {
        for (uint32_t side=0; side<=1; ++side) {
            for (uint32_t i=0; i<n; ++i) {
                struct cf_progress_record e = {9,c,cf_visit(n,pass,side,i),pass,2,
                    side ? cf_visit(n,pass,0,i) : UINT32_MAX,side ? 2u : 0u,1};
                const uint32_t t = cf_progress(n,9,c,e);
                if (t != c+1 || cf_progress(n,9,t,e) || cf_progress(n,10,c,e)) return 0;
                e.verified = 0;
                if (cf_progress(n,9,c,e)) return 0;
                c = t;
            }
        }
    }
    return c == 4*n+1;
}

static int read_row(uint32_t row[11])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 11; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 10) {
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
        uint32_t v[11];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_progress_record e = {v[3],v[4],v[5],v[6],v[7],v[8],v[9],v[10]};
        if (printf("%" PRIu32 "\n",cf_progress(v[0],v[1],v[2],e)) < 0) return 1;
    }
    if (!covers(384) || !covers(1536)) return 3;
    return ferror(stdout) || fflush(stdout) != 0;
}
