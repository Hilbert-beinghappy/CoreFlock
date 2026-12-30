#include "cf_bytes.h"

#include <inttypes.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

/* Keep both data slots physically adjacent. Receipts belong to this test controller. */
struct pool {
    struct cf_slot slots[2];
    _Alignas(4) struct cf_payload data[2];
    uint32_t wiped[2];
};

_Static_assert(__STDC_VERSION__ == 201710L && CHAR_BIT == 8, "C17 byte model");
_Static_assert(sizeof(struct cf_payload) == 4 && offsetof(struct cf_payload, b0) == 0 &&
               offsetof(struct cf_payload, b1) == 1 && offsetof(struct cf_payload, b2) == 2 &&
               offsetof(struct cf_payload, b3) == 3, "payload ABI");
_Static_assert(sizeof(struct cf_slot) == 16 && sizeof(struct pool) == 48 &&
               offsetof(struct pool, data) % 4 == 0, "no unobserved padding");

static int read_row(uint32_t row[7])
{
    int c = getchar();
    if (c == EOF) return ferror(stdin) ? -1 : 0;
    for (size_t i = 0; i < 7; ++i) {
        uint32_t value = 0;
        if (c < '0' || c > '9') return -1;
        do {
            const uint32_t digit = (uint32_t)(c - '0');
            if (value > (UINT32_MAX - digit) / 10u) return -1;
            value = 10u * value + digit;
            c = getchar();
        } while (c >= '0' && c <= '9');
        row[i] = value;
        if (i < 6) {
            if (c != ' ') return -1;
            c = getchar();
        }
    }
    return !ferror(stdin) && (c == '\n' || c == EOF) ? 1 : -1;
}

static int safe(const struct pool *p)
{
    const struct cf_payload zero = {0};
    for (size_t i = 0; i < 2; ++i) {
        const struct cf_slot s = p->slots[i];
        if (s.phase > 6 || s.used > 4 || (s.phase == 0) != (s.used == 0) ||
            (s.phase != 0 && s.gen == 0) || (p->wiped[i] && s.phase != CF_DRAIN)) return 0;
        if ((s.phase == CF_FREE || s.phase == CF_RESERVED || p->wiped[i]) &&
            memcmp(&p->data[i], &zero, sizeof zero) != 0) return 0;
    }
    return 1;
}

/* Verify the complete write frame, including the other slot and both receipts.
 * The independent trace checks every metadata result returned by cf_step. */
static int apply(struct pool *p, const uint32_t row[7], uint32_t *ok, uint32_t *readback)
{
    const uint32_t i = row[0], op = row[1], k = row[2], gen = row[3], seq = row[4];
    const uint32_t index = row[5], value = row[6];
    struct pool expected = *p;
    uint32_t result = *readback;
    *ok = 0;
    if (i > 1) return 1;
    const struct cf_slot s = p->slots[i];
    if (op == 0 && index == 0 && (k != CF_CLEARED || p->wiped[i])) {
        *ok = cf_step(&p->slots[i], (struct cf_event){k, gen, seq, value});
        if (*ok) {
            if (memcmp(&s, &p->slots[i], sizeof s) == 0) return 0;
            expected.slots[i] = p->slots[i];
            p->wiped[i] = 0;
            expected.wiped[i] = 0;
        }
    } else if (op == 1) {
        const int owned = s.gen == gen && s.seq == seq;
        const int active = owned && s.phase == CF_BUSY && index < s.used && index < 4;
        const int read_ok = active && k == 0 && value == 0;
        const int write_ok = active && k == 1 && value <= UINT8_MAX;
        const int erase_ok = owned && s.phase == CF_DRAIN && k == 2 && index == 0 && value == 0;
        unsigned char bytes[4];
        memcpy(bytes, &expected.data[i], sizeof bytes);
        if (read_ok) result = bytes[index];
        if (write_ok) bytes[index] = (unsigned char)value;
        if (erase_ok) {
            memset(bytes, 0, sizeof bytes);
            expected.wiped[i] = 1;
        }
        memcpy(&expected.data[i], bytes, sizeof bytes);
        *ok = cf_access(s, &p->data[i], k, gen, seq, index, value, readback);
        if (*ok != (uint32_t)(read_ok || write_ok || erase_ok)) return 0;
        if (*ok && k == 2) p->wiped[i] = 1;
    }
    return *ok <= 1 && *readback == result && memcmp(p, &expected, sizeof expected) == 0 &&
           safe(p);
}

/* Poison three padding bytes. Losing evidence invalidates a successful wipe,
 * even if the data is already zero when the same generation is reconciled. */
static int check_receipts(void)
{
    struct pool p = {
        .slots = {{CF_DRAIN, 1, 1, 1}, {CF_BUSY, 2, 1, 4}},
        .data = {{1, 2, 3, 4}, {17, 18, 19, 20}}
    };
    static const uint32_t trace[][8] = {
        /* slot op action gen seq offset value expected-success */
        {0, 0, 8, 1, 1, 0, 0, 0},
        {0, 1, 2, 1, 0, 0, 0, 0},
        {0, 1, 2, 1, 1, 0, 0, 1},
        {0, 0, 8, 1, 0, 0, 0, 0},
        {1, 1, 1, 2, 1, 0, 255, 1},
        {0, 0, 7, 1, 1, 0, 0, 1},
        {0, 0, 9, 1, 1, 0, 0, 1},
        {0, 0, 8, 1, 1, 0, 0, 0},
        {0, 1, 2, 1, 1, 0, 0, 1},
        {0, 0, 8, 1, 1, 0, 0, 1}
    };
    for (size_t j = 0; j < sizeof trace / sizeof trace[0]; ++j) {
        uint32_t ok, readback = 19;
        if (!apply(&p, trace[j], &ok, &readback) || ok != trace[j][7] || readback != 19) return 0;
        if (p.wiped[0] != (uint32_t)((j >= 2 && j <= 4) || j == 8)) return 0;
    }
    return p.slots[0].phase == CF_FREE && p.data[1].b0 == 255;
}

static int replay(struct pool *p, const uint32_t row[7])
{
    uint32_t ok, readback = UINT32_MAX;
    if (!apply(p, row, &ok, &readback)) return 0;
    if (printf("%" PRIu32 " %" PRIu32, ok, readback) < 0) return 0;
    for (size_t i = 0; i < 2; ++i) {
        const struct cf_slot s = p->slots[i];
        const struct cf_payload d = p->data[i];
        if (printf(" %" PRIu32 " %" PRIu32 " %" PRIu32 " %" PRIu32
                   " %u %u %u %u %" PRIu32, s.phase, s.gen, s.seq, s.used,
                   (unsigned)d.b0, (unsigned)d.b1, (unsigned)d.b2, (unsigned)d.b3,
                   p->wiped[i]) < 0) return 0;
    }
    return putchar('\n') != EOF;
}

int main(void)
{
    struct pool p = {0};
    uint32_t row[7];
    size_t count = 0;
    int status;
    if (!check_receipts()) {
        fputs("byte wipe or receipt check failed\n", stderr);
        return 1;
    }
    while ((status = read_row(row)) == 1) {
        ++count;
        if (!replay(&p, row)) {
            fprintf(stderr, "invalid transition or write failure at row %zu\n", count);
            return 1;
        }
    }
    if (status < 0 || count == 0) {
        fprintf(stderr, "invalid input at row %zu\n", count + 1);
        return 2;
    }
    return fflush(stdout) == EOF ? 1 : 0;
}
