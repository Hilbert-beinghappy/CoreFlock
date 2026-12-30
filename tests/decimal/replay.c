// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_decimal.h"
#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(CHAR_BIT == 8 && sizeof(struct cf_decimal) == 16 &&
               _Alignof(struct cf_decimal) == 8, "decimal ABI");
_Static_assert(_Generic(&cf_digit, struct cf_decimal (*)(struct cf_decimal, uint64_t): 1,
                        default: 0), "decimal signature");
#define WORD(x, i) _Static_assert(offsetof(struct cf_decimal, x) == (i) * 8 && \
    _Generic(((struct cf_decimal *)0)->x, uint64_t: 1, default: 0), #x)
WORD(value, 0); WORD(state, 1);

static int read_row(uint64_t row[3])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 3; ++i) {
        uint64_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint64_t digit = (uint64_t)(c - '0');
            if (value > (UINT64_MAX - digit) / 10u) return -1;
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
        uint64_t v[3];
        const int input = read_row(v);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_decimal result = cf_digit((struct cf_decimal){v[0],v[1]},v[2]);
        if (printf("%" PRIu64 " %" PRIu64 "\n",result.value,result.state) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
