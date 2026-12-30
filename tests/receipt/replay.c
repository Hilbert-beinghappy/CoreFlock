// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_receipt.h"
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
_Static_assert(CHAR_BIT == 8 && UINT_MAX == UINT32_MAX &&
               sizeof(struct cf_receipt) == 40 && _Alignof(struct cf_receipt) == 4 &&
               offsetof(struct cf_receipt, completed) == 16 && offsetof(struct cf_receipt, digest) == 36,
               "receipt ABI");
_Static_assert(_Generic(&cf_receipt_result, unsigned (*)(struct cf_receipt): 1,
                        default: 0), "receipt signature");

static int read_row(unsigned row[10])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 10; ++i) {
        unsigned value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const unsigned digit = (unsigned)(c - '0');
            if (value > (UINT_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 9) {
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
        unsigned row[10];
        const int input = read_row(row);
        if (!input) break;
        if (input < 0) {
            fprintf(stderr, "invalid input at row %u\n", i);
            return 2;
        }
        const struct cf_receipt s = {
            row[0],row[1],row[2],row[3],row[4],row[5],row[6], row[7],row[8],row[9]
        };
        if (printf("%u\n", cf_receipt_result(s)) < 0) return 1;
    }
    return ferror(stdout) || fflush(stdout) != 0;
}
