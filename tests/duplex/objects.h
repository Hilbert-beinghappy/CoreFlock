// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_OBJECTS_H
#define CF_TEST_OBJECTS_H
#include "object.h"
#include <stdlib.h>

/* Independent fixtures generated with LC_ALL=C awk, then GNU sha256sum. */
static const struct fixture { uint32_t total; const char *sha; } fixtures[] = {
    {8192,"25df2449b2e5a35fea14e02a7158e283801a1069c9f84631b9a9dacb2f809a7f"},
    {65536,"4b640d85ab3ba30fd02c9fc9db4a8928f416322ad27022ea58a65aaee68a4df2"},
    {262144,"31a1f9dea0169551092d05e8bf4a446228c8c3eb4c9b713c66adcb7fd53c89be"},
    {2097152,"1e075c8d478ad21844e33e830a695ef03a4d2488b69ee275bd8947618bb1be1e"}
};

static int verified(struct deadline limit, unsigned char *buf, struct fixture spec)
{
    for (uint32_t i=0; i<spec.total; ++i) if (buf[i] != i%251u) return 0;
    int in[2], out[2];
    if (pipe(in)) return 0;
    if (pipe(out)) { close(in[0]); close(in[1]); return 0; }
    const pid_t child = fork();
    if (!child) {
        if (dup2(in[0],0) < 0 || dup2(out[1],1) < 0) _exit(2);
        close(in[0]); close(in[1]); close(out[0]); close(out[1]);
        char *args[] = {"sha256sum",NULL}, *env[] = {"LC_ALL=C",NULL};
        execve("/usr/bin/sha256sum",args,env);
        _exit(2);
    }
    close(in[0]); close(out[1]);
    int ok = child > 0 && io(limit,NULL,0,in[1],buf,spec.total,1);
    if (close(in[1])) ok = 0;
    char line[68];
    ok = ok && io(limit,NULL,0,out[0],line,sizeof line,0);
    if (close(out[0])) ok = 0;
    int status;
    if (child < 0 || waitpid(child,&status,0) != child ||
        !WIFEXITED(status) || WEXITSTATUS(status) != 0) return 0;
    return ok && !memcmp(line,spec.sha,64) && !memcmp(line+64,"  -\n",4);
}

static int channels_open(struct streams f)
{
    struct pollfd p[] = {{f.cr,0,0},{f.cw,0,0},{f.dr,0,0},{f.dw,0,0}};
    return poll(p,4,0) == 0;
}

static int object_exchange(struct streams f, struct meter *meter, unsigned char *buf,
                           struct trial_key key, struct fixture spec, int tx, int report)
{
    struct deadline limit = {0,10000};
    if (!sample_ms(&limit.start)) return 0;
    const uint64_t setup = limit.start;
    if (tx) {
        for (uint32_t i=0; i<key.total; ++i) buf[i] = (unsigned char)(i%251u);
        if (!verified(limit,buf,spec)) return 0;
    } else memset(buf,0xff,key.total);
    uint64_t begin,arrived,checked,done;
    if (!sample_ms(&begin)) return 0;
    uint32_t pos = 0;
    while (pos < key.total) {
        struct span_header h = make_span(key,pos);
        if (!channels_open(f) || !io(limit,meter,1,tx ? f.dw : f.dr,&h,sizeof h,tx)) return 0;
        const uint32_t end = propose_span(key,pos,h);
        const uint32_t count = span_width(key.total,pos);
        if (end <= pos || end-pos != count || end > key.total) return 0;
        if (!io(limit,meter,1,tx ? f.dw : f.dr,buf+pos,count,tx)) return 0;
        if (end < key.total) {
            if (!channels_open(f) || finish_span(key,pos,end,count,0) != 1) return 0;
            pos = end;
        } else break;
    }
    if (!sample_ms(&arrived) || (!tx && !verified(limit,buf,spec)) ||
        !sample_ms(&checked) || !channels_open(f)) return 0;
    struct ping ack = packet(key.binding,key.op,key.total,2);
    if (!tx && finish_span(key,pos,key.total,key.total-pos,1) != 2) return 0;
    if (!io(limit,meter,0,tx ? f.cr : f.cw,&ack,sizeof ack,!tx)) return 0;
    const struct ping expected = packet(key.binding,key.op,key.total,2);
    if (memcmp(&ack,&expected,sizeof ack) || !sample_ms(&done) ||
        setup > begin || begin > arrived || arrived > checked || checked > done) return 0;
    if (report && printf("object %u %u %d %llu %llu %llu %llu\n",key.op,key.total,tx,
        (unsigned long long)(begin-setup),(unsigned long long)(arrived-begin),
        (unsigned long long)(checked-arrived),(unsigned long long)(done-begin)) < 0) return 0;
    return 1;
}

static int matrix(struct streams f, struct meter *meter, unsigned role,
                  unsigned generation, int report, unsigned rounds)
{
    unsigned char *buf = malloc(2097152);
    if (!buf) return 0;
    int ok = 1;
    uint32_t op = 0;
    uint64_t data = meter->bytes[1], ctrl = meter->bytes[0];
    for (unsigned i=0; i<4 && ok; ++i) {
        const struct fixture spec = fixtures[i];
        for (unsigned j=0; j<2*rounds && ok; ++j) {
            const int tx = (j%2)+1 == role;
            const struct trial_key k = {generation,++op,spec.total};
            ok = object_exchange(f,meter,buf,k,spec,tx,report);
            if (tx) data += spec.total + 48u*((spec.total+16383u)/16384u);
            else ctrl += 16;
        }
    }
    free(buf);
    return ok && meter->bytes[1] == data && meter->bytes[0] == ctrl;
}
#endif
