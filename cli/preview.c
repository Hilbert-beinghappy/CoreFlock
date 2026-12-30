// SPDX-License-Identifier: AGPL-3.0-only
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

static int snapshot(struct cf_admission *v)
{
    _Static_assert(sizeof *v == 160, "owner ABI");
    size_t pos = 0;
    while (pos < sizeof *v) {
        ssize_t k = read(3, (unsigned char *)v + pos, sizeof *v - pos);
        if (k < 0 && errno == EINTR) continue;
        if (k <= 0) return 0;
        pos += (size_t)k;
    }
    return 1;
}

static int respond(struct frame *f)
{
    struct cf_admission v;
    if (!snapshot(&v)) return 0;
    uint64_t request = 0, bytes = 0;
    if (take(f, "{\"v\":1,\"op\":\"preview\",\"request\":\"")) {
        request = field(f);
        if (take(f, "\",\"bytes\":\"")) bytes = field(f);
        if (!take(f, "\"}") || f->pos != f->n) bytes = 0;
    }
    enum result code = verdict(v, f->n, request, bytes);
    if (code == FORMAT) request = bytes = 0;
    static const char *const reasons[] = {"format", "ok", "capacity", "policy"};
    return printf("{\"v\":1,\"request\":\"%" PRIu64 "\",\"job\":null,"
                  "\"status\":\"%s\",\"reason\":\"%s\",\"retry\":%s,"
                  "\"time_ms\":\"%" PRIu64 "\",\"bytes\":\"%" PRIu64 "\"}\n",
                  request, code == ELIGIBLE ? "eligible" : "denied", reasons[code],
                  code == CAPACITY ? "true" : "false", v.now, bytes) > 0 && fflush(stdout) == 0;
}

int main(int argc, char **argv)
{
    (void)argv;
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
