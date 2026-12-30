// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_touch.h"
#include <limits.h>
#include <stdio.h>
#include <string.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX && sizeof(uint8_t) == 1, "touch ABI");
_Static_assert(_Generic(&cf_touch, unsigned (*)(uint8_t *, unsigned, unsigned): 1,
                        default: 0), "touch signature");

static int read_row(unsigned row[2])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 2; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 1) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    if (ferror(stdin) || (c != '\n' && c != EOF)) return -1;
    return 1;
}

int main(void)
{
    _Alignas(4096) static uint8_t area[5u * 4096u];
    uint8_t *const p = area + 4096u;
    for (unsigned i = 1; ; ++i) {
        unsigned row[2];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0 || (row[0] > 3 && row[0] <= 200704 && row[1] < 256)) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        memset(area, 0x5a, sizeof area);
        p[0] = 17;
        p[4096] = 34;
        p[8192] = 51;
        const unsigned code = cf_touch(p, row[0], row[1]);
        for (size_t j = 0; j < sizeof area; ++j) {
            if (j != 4096 && j != 8192 && j != 12288 && area[j] != 0x5a) return 3;
        }
        if (printf("%u %u %u %u\n", code, (unsigned)p[0], (unsigned)p[4096],
                   (unsigned)p[8192]) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
