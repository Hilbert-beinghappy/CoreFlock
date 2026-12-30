// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_FRAME_H
#define CF_FRAME_H
#include "preview.h"
#include "cf_decimal.h"
#include <errno.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

struct frame { unsigned char data[FRAME_MAX]; size_t n, pos; };

static int take(struct frame *f, const char *literal)
{
    size_t k = strlen(literal);
    if (!span(f->n, f->pos, k) || memcmp(f->data + f->pos, literal, k)) return 0;
    f->pos += k;
    return 1;
}

static uint64_t field(struct frame *f)
{
    struct cf_decimal d = {0, 0};
    while (span(f->n, f->pos, 1) && f->data[f->pos] != '"')
        d = cf_digit(d, f->data[f->pos++]);
    return d.state == 1 ? d.value : 0;
}

static int snapshot(void *v, size_t size)
{
    _Static_assert(sizeof(struct cf_admission) == 160, "owner ABI");
    size_t pos = 0;
    while (pos < size) {
        ssize_t k = read(3, (unsigned char *)v + pos, size - pos);
        if (k < 0 && errno == EINTR) continue;
        if (k <= 0) return 0;
        pos += (size_t)k;
    }
    return 1;
}

static int serve(int argc, int (*respond)(struct frame *))
{
    if (argc != 1) return 2;
    struct frame f = {0};
    int c;
    while ((c = getchar()) != EOF) {
        if (c == '\n') {
            if (!respond(&f)) return 2;
            f.n = f.pos = 0;
        } else if (f.n < FRAME_MAX) {
            f.data[f.n++] = (unsigned char)c;
        } else {
            f.n = FRAME_MAX + 1;
        }
    }
    return ferror(stdin) || f.n ? 2 : 0;
}
#endif
