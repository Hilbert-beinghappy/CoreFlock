// SPDX-License-Identifier: AGPL-3.0-only
#include "input.h"
#include <stdio.h>
#include <string.h>

static int trace(void)
{
    const struct cf_pair a = authority(1,6), b = authority(2,6);
    const struct record h = emit_record(a,7,1,1), d = emit_record(b,7,2,2);
    if (accept_records(a,7,2,emit_record(b,7,2,1),d)) return 2; /* no live flags */
    for (size_t n = 0; n <= 49; ++n)
        if (printf("%u\n",inspect_record(h,n,1,1,1,6)) < 0) return 2;
    if (printf("%u\n%u\n%u\n%u\n",inspect_record(h,48,0,1,1,6),
               inspect_record(h,48,1,1,2,6),inspect_record(h,48,1,1,1,7),
               inspect_record(d,48,1,2,2,6)) < 0) return 2;
    return fflush(stdout) != 0;
}

int main(int argc, char **argv)
{
    if (argc == 1) return trace();
    if (argc != 5) return 2;
    const uint32_t phase = !strcmp(argv[2],"hello") ? 1u : !strcmp(argv[2],"ack") ? 2u : 0u;
    const uint32_t lane = !strcmp(argv[3],"control") ? 1u : !strcmp(argv[3],"data") ? 2u : 0u;
    uint32_t generation = 0;
    for (const char *s = argv[4]; *s; ++s) {
        if (*s < '0' || *s > '9') return 2;
        const uint32_t digit = (uint32_t)(*s - '0');
        if (generation > (UINT32_MAX - digit) / 10u) return 2;
        generation = generation * 10u + digit;
    }
    if (!phase || !lane || !generation) return 2;
    if (!strcmp(argv[1],"emit")) {
        const struct record m = emit_record(authority(phase,generation),7,phase,lane);
        return fwrite(&m,1,sizeof m,stdout) == sizeof m && fflush(stdout) == 0 ? 0 : 2;
    }
    if (strcmp(argv[1],"verify")) return 2;
    struct record m = {0};
    const size_t count = fread(&m,1,sizeof m,stdin);
    const int tail = getchar();
    return inspect_record(m,count,tail == EOF && !ferror(stdin),phase,lane,generation) ? 0 : 1;
}
