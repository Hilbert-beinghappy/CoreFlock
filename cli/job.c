// SPDX-License-Identifier: AGPL-3.0-only
#define _DEFAULT_SOURCE
#include "frame.h"
#include "job.h"
#include "cf_touch.h"
#include <sys/mman.h>

static enum phase run_page(void)
{
    if (sysconf(_SC_PAGESIZE) != 4096) return FAILED;
    uint8_t *p = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED) return FAILED;
    uint32_t touched = cf_touch(p, 1, 165);
    uint8_t marker = *p;
    return finish(touched, marker, munmap(p, 4096) == 0);
}

static int respond(struct frame *f)
{
    static struct job_slot s;
    struct job_context c;
    _Static_assert(sizeof c == 168, "job ABI");
    if (!snapshot(&c, sizeof c)) return 0;
    enum command op = INVALID;
    uint64_t r = 0;
    if (take(f, "{\"v\":1,\"op\":\"submit\",\"request\":\"")) op = SUBMIT;
    else if (take(f, "{\"v\":1,\"op\":\"status\",\"request\":\"")) op = STATUS;
    if (op != INVALID) {
        r = field(f);
        if (!take(f, "\"}") || f->pos != f->n) r = 0;
    }
    enum decision d = decide_job(s, c, r, op);
    if (d == REJECT)
        return printf("{\"v\":1,\"request\":\"%" PRIu64 "\",\"job\":null,\"status\":\"denied\","
                      "\"reason\":\"rejected\",\"retry\":false,\"time_ms\":\"%" PRIu64
                      "\",\"bytes\":\"0\"}\n", r, c.v.now) > 0 && fflush(stdout) == 0;
    if (d == START) s = (struct job_slot){c.principal, r, ACCEPTED};
    static const char *const names[] = {"empty","accepted","completed","failed"};
    int sent = printf("{\"v\":1,\"request\":\"%" PRIu64 "\",\"job\":\"%" PRIu64
                      "\",\"status\":\"%s\",\"reason\":\"%s\",\"retry\":false,"
                      "\"time_ms\":\"%" PRIu64 "\",\"bytes\":\"4096\"}\n",
                      r, s.id, names[s.phase], s.phase == FAILED ? "page" : "ok", c.v.now);
    if (sent <= 0 || fflush(stdout)) return 0;
    if (d == START) s.phase = run_page();
    return 1;
}

int main(int argc, char **argv)
{
    (void)argv;
    return serve(argc, respond);
}
