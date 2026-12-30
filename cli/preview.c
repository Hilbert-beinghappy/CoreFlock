// SPDX-License-Identifier: AGPL-3.0-only
#include "frame.h"

static int respond(struct frame *f)
{
    struct cf_admission v;
    if (!snapshot(&v, sizeof v)) return 0;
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
    return serve(argc, respond);
}
