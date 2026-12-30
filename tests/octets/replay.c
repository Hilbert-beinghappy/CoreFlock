// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_octets.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_octets) == 4 && _Alignof(struct cf_octets) == 1 &&
               offsetof(struct cf_octets, d) == 3, "octets ABI");
_Static_assert(_Generic(&cf_encode32, struct cf_octets (*)(unsigned): 1, default: 0), "encode");
_Static_assert(_Generic(&cf_decode32, unsigned (*)(struct cf_octets): 1, default: 0), "decode");

static int read_row(unsigned row[5])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 5; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        if (i && value > UINT8_MAX) return -1;
        row[i] = value;
        if (i < 4) {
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
        unsigned row[5];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_octets v = {
            (uint8_t)row[1], (uint8_t)row[2], (uint8_t)row[3], (uint8_t)row[4]
        };
        const struct cf_octets w = cf_encode32(row[0]);
        if (printf("%u %u %u %u %u\n", (unsigned)w.a, (unsigned)w.b, (unsigned)w.c,
                   (unsigned)w.d, cf_decode32(v)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
