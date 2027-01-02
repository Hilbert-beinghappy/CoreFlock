// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TEST_OBJECTS_H
#define CF_TEST_OBJECTS_H
#include "object.h"
#include "cf_decimal.h"
#include "cf_touch.h"
#include <dlfcn.h>
#include "../guest/mapping_probe.h"
#include "../guest/capacity_mapping.h"
#include <sys/mman.h>
#include "../guest/receiver.h"
#include <sys/resource.h>
#include <inttypes.h>
#include <stdlib.h>
#include <sys/random.h>

/* Independent fixtures generated with LC_ALL=C awk, then GNU sha256sum. */
static const struct fixture { uint32_t total; const char *sha; unsigned shift; } fixtures[] = {
    {8192,"25df2449b2e5a35fea14e02a7158e283801a1069c9f84631b9a9dacb2f809a7f",0},
    {65536,"4b640d85ab3ba30fd02c9fc9db4a8928f416322ad27022ea58a65aaee68a4df2",0},
    {262144,"31a1f9dea0169551092d05e8bf4a446228c8c3eb4c9b713c66adcb7fd53c89be",0},
    {2097152,"1e075c8d478ad21844e33e830a695ef03a4d2488b69ee275bd8947618bb1be1e",0}
};

static const struct fixture second_object = {
    2097152,"2050a2db8e5b24ac7bc3d98a3242527c3183100473abc5a278a282d6e46d9c3f",1
};

static int hash_buffer(struct deadline limit, unsigned char *buf, uint32_t total, char result[64])
{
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
    int ok = child > 0 && io(limit,NULL,0,in[1],buf,total,1);
    if (close(in[1])) ok = 0;
    char line[68];
    ok = ok && io(limit,NULL,0,out[0],line,sizeof line,0);
    if (close(out[0])) ok = 0;
    int status;
    if (child < 0 || waitpid(child,&status,0) != child ||
        !WIFEXITED(status) || WEXITSTATUS(status) != 0) return 0;
    if (!ok || memcmp(line+64,"  -\n",4)) return 0;
    memcpy(result,line,64);
    return 1;
}

/* Do not let two concurrent helper children inherit each other's pipe writers. */
static pthread_mutex_t hash_lock = PTHREAD_MUTEX_INITIALIZER;

static int verified(struct deadline limit, unsigned char *buf, struct fixture spec)
{
    if (pthread_mutex_lock(&hash_lock)) return 0;
    char actual[64];
    int ok = hash_buffer(limit,buf,spec.total,actual) && !memcmp(actual,spec.sha,64);
    if (spec.shift != UINT32_MAX)
        for (uint32_t i=0; ok && i<spec.total; ++i) ok = buf[i] == (i+spec.shift)%251u;
    if (pthread_mutex_unlock(&hash_lock)) _exit(3);
    return ok;
}

static int channels_open(struct streams f)
{
    struct pollfd p[] = {{f.cr,0,0},{f.cw,0,0},{f.dr,0,0},{f.dw,0,0}};
    return poll(p,4,0) == 0;
}

static int object_exchange(struct streams f, struct meter *meter, unsigned char *buf,
                           struct trial_key key, struct fixture spec, int tx, int report)
{
    struct deadline limit = {0,object_budget(key.op >= 129)};
    if (!sample_ms(&limit.start)) return 0;
    const uint64_t setup = limit.start;
    if (tx) {
        if (key.op < 321)
            for (uint32_t i=0; i<key.total; ++i) buf[i] = (unsigned char)(i%251u);
        if (!verified(limit,buf,spec)) return 0;
    } else memset(buf,0xff,key.total);
    waits = (struct poll_times){0};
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
    if (report && printf("wait %u %d %llu %llu %llu\n",key.op,tx,
        (unsigned long long)waits.lane[1],(unsigned long long)waits.lane[0],
        (unsigned long long)waits.sleep) < 0) return 0;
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

struct flow {
    struct streams streams;
    struct meter *meter;
    unsigned generation, sender, round, count;
    int tx, ok;
};

static void *transfer_flow(void *arg)
{
    struct flow *v = arg;
    const struct fixture spec = fixtures[3];
    unsigned char *buf = malloc(spec.total);
    v->ok = buf != NULL;
    for (unsigned i=0; v->ok && i<v->count; ++i) {
        const struct trial_key key = {v->generation,flow_op(v->round,v->sender,i),spec.total};
        uint64_t start,stop;
        v->ok = sample_ms(&start);
        if (!v->ok) break;
        v->ok = object_exchange(v->streams,v->meter,buf,key,spec,v->tx,v->count == 32);
        if (!v->ok && v->count == 32 && sample_ms(&stop) && stop >= start) {
            fprintf(stderr,"failed op=%u tx=%d elapsed_ms=%llu\n",key.op,v->tx,
                    (unsigned long long)(stop-start));
            fflush(stdout);
        }
    }
    free(buf);
    if (!v->ok) {
        if (pthread_mutex_lock(&meter_lock)) _exit(3);
        (void)cf_permit(&v->meter->state,0,0,0,1);
        if (pthread_mutex_unlock(&meter_lock)) _exit(3);
    }
    return NULL;
}

static int counter(const char *path, uint64_t *out)
{
    FILE *fp = fopen(path,"r");
    if (!fp) return 0;
    struct cf_decimal d = {0,0};
    int c;
    while ((c = fgetc(fp)) != EOF && c != '\n') {
        d = cf_digit(d,(uint64_t)c);
        if (d.state != 1) break;
    }
    const int ok = d.state == 1 && c == '\n' && fgetc(fp) == EOF && !ferror(fp);
    if (fclose(fp) || !ok) return 0;
    *out = d.value;
    return 1;
}

static int report_memory(unsigned round, int sampled, uint64_t before)
{
    uint64_t cap,swap,current,high;
    if (!counter("/sys/fs/cgroup/memory.max",&cap) ||
        !counter("/sys/fs/cgroup/memory.swap.max",&swap) ||
        cap != 268435456 || swap) return 0;
    if (!sampled || !counter("/sys/fs/cgroup/memory.current",&current) ||
        !counter("/sys/fs/cgroup/memory.peak",&high))
        return printf("memory %u missing\n",round) > 0;
    const unsigned kind = peak_class(cap,swap,before,current,high);
    return printf("memory %u %u %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64
                  " %" PRIu64 "\n",round,kind,cap,swap,before,current,high) > 0 && kind;
}

static int sustain(struct streams f, struct meter *meter, unsigned role,
                   unsigned generation, unsigned mode, unsigned count)
{
    const int send = active_flow(mode,role);
    const int receive = active_flow(mode,3u-role);
    for (unsigned r=0; r<(count == 32 ? 3u : 1u); ++r) {
        uint64_t before = 0;
        const int sampled = count == 32 && counter("/sys/fs/cgroup/memory.peak",&before);
        struct flow tx = {f,meter,generation,role,r,count,1,1};
        struct flow rx = {f,meter,generation,3u-role,r,count,0,1};
        const uint64_t data = meter->bytes[1], ctrl = meter->bytes[0];
        const uint64_t incoming = meter->received[1], replies = meter->received[0];
        uint64_t start,end;
        if (!sample_ms(&start)) return 0;
        pthread_t thread;
        if (receive && pthread_create(&thread,NULL,transfer_flow,&rx)) return 0;
        if (send) transfer_flow(&tx);
        if (receive && pthread_join(thread,NULL)) _exit(3);
        if (!tx.ok || !rx.ok || !sample_ms(&end) || end <= start ||
            meter->bytes[1] < data || meter->bytes[0] < ctrl ||
            meter->received[1] < incoming || meter->received[0] < replies) return 0;
        const unsigned sent = send ? count : 0, received = receive ? count : 0;
        const uint64_t ds = meter->bytes[1]-data, dr = meter->received[1]-incoming;
        const uint64_t cs = meter->bytes[0]-ctrl, cr = meter->received[0]-replies;
        if (!reconciled(sent,ds,cr) || !reconciled(received,dr,cs)) return 0;
        if ((count == 32 || (report_samples && role == 1)) &&
            printf("account %u %u %u %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                   r,sent,received,ds,dr,cs,cr) < 0) return 0;
        if (count == 32 && !report_memory(r,sampled,before)) return 0;
        if (count == 32 && (printf("round %u %llu\n",r,(unsigned long long)(end-start)) < 0 ||
                            fflush(stdout))) return 0;
    }
    return 1;
}

/* In this private trial there are no application readers or external grants.
   Losing either participant invalidates the entire volatile attempt. */
struct movement {
    struct streams f;
    struct meter *meter;
    unsigned char *slot;
    struct trial_key key;
    int tx,report,ok;
};

static void *move_slot(void *arg)
{
    struct movement *m = arg;
    const struct fixture spec = object_id(m->key) == 1 ? fixtures[3] : second_object;
    m->ok = object_exchange(m->f,m->meter,m->slot,m->key,spec,m->tx,m->report);
    return NULL;
}

static int wipe_slot(volatile unsigned char *slot)
{
    for (unsigned i=0; i<2097152; ++i) slot[i] = 0;
    for (unsigned i=0; i<2097152; ++i) if (slot[i]) return 0;
    return 1;
}

struct swap_trial {
    struct streams f;
    struct meter *meter;
    unsigned generation,role,committed,phase;
    unsigned char *slots[2];
    int command,reply;
};

static int confirm_ticket(struct swap_trial *t, struct deadline limit,
                          unsigned ticket, unsigned event, unsigned expected)
{
    struct cf_completion record = {cf_encode32(ticket),cf_encode32(event),cf_encode32(1)};
    unsigned char phase;
    return ticket && channels_open(t->f) &&
           io(limit,NULL,0,t->command,&record,sizeof record,1) &&
           io(limit,NULL,0,t->reply,&phase,1,0) && phase == expected && channels_open(t->f);
}

static int confirm_step(struct swap_trial *t, struct deadline limit,
                        unsigned pair_id, unsigned event, unsigned expected)
{
    return confirm_ticket(t,limit,supervisor_ticket(pair_id,event),event,expected);
}

static int signal_move(struct swap_trial *t, unsigned pair_id, unsigned event,
                       unsigned sender, struct deadline limit)
{
    const int send = t->role == sender;
    const struct ping expected = packet(t->generation,pair_id,sender,event);
    struct ping wire = expected;
    if (!channels_open(t->f) ||
        !io(limit,t->meter,0,send ? t->f.cw : t->f.cr,&wire,sizeof wire,send)) return 0;
    t->phase = swap_step(t->phase,event,pair_id,cf_decode32(wire.seq),
                         channels_open(t->f) != 0,memcmp(&wire,&expected,sizeof wire) == 0);
    return t->phase != 0;
}

static int swap_once(struct swap_trial *t, int report)
{
    const unsigned pair_id = t->committed+1, role = t->role;
    unsigned char *old = t->slots[t->committed%2], *tmp = t->slots[pair_id%2];
    struct deadline limit = {0,45000};
    uint64_t ready,checked,published,end;
    if (t->phase || !sample_ms(&limit.start) ||
        !signal_move(t,pair_id,1,1,limit) || !signal_move(t,pair_id,2,2,limit) ||
        !confirm_step(t,limit,pair_id,CF_REQUEST_RESERVED,CF_RECEIVING) || !sample_ms(&ready)) return 0;
    struct movement tx = {t->f,t->meter,old,
        {t->generation,swap_op(pair_id,role),2097152},1,report,0};
    struct movement rx = {t->f,t->meter,tmp,
        {t->generation,swap_op(pair_id,3u-role),2097152},0,report,0};
    pthread_t thread;
    if (pthread_create(&thread,NULL,move_slot,&rx)) return 0;
    move_slot(&tx);
    if (pthread_join(thread,NULL)) _exit(3);
    t->phase = swap_step(t->phase,3,pair_id,pair_id,channels_open(t->f) != 0,tx.ok && rx.ok);
    if (!t->phase || !confirm_step(t,limit,pair_id,CF_VERIFIED,CF_PREPARED) ||
        !sample_ms(&checked) ||
        !signal_move(t,pair_id,4,1,limit) || !signal_move(t,pair_id,5,2,limit) ||
        !confirm_step(t,limit,pair_id,CF_COMMITTED,CF_SETTLING)) return 0;
    /* A publishes both locations with one parity change. B retains its old
       slot until SETTLE. No thread can still reference the outgoing bytes. */
    if (role == 1) t->committed = pair_id;
    if (!sample_ms(&published) || !signal_move(t,pair_id,6,1,limit)) return 0;
    if (role == 2) t->committed = pair_id;
    if (!wipe_slot(old) || !signal_move(t,pair_id,7,2,limit) ||
        !confirm_step(t,limit,pair_id,CF_SETTLED,CF_IDLE) || !sample_ms(&end) ||
        ready < limit.start || checked < ready || published < checked || end < published) return 0;
    t->phase = 0;
    return !report || (printf("swap %u %u %llu %llu %llu %llu\n",pair_id,
        swap_source(t->committed,role),(unsigned long long)(ready-limit.start),
        (unsigned long long)(checked-ready),(unsigned long long)(published-checked),
        (unsigned long long)(end-published)) > 0 && !fflush(stdout));
}

static int swap_trial(struct streams f, struct meter *meter, unsigned role,
                      unsigned generation, int report, int command, int reply)
{
    struct swap_trial t = {f,meter,generation,role,0,0,
                           {malloc(2097152),calloc(1,2097152)},command,reply};
    int ok = t.slots[0] && t.slots[1];
    if (ok) {
        for (unsigned i=0; i<2097152; ++i)
            t.slots[0][i] = (unsigned char)((i+role-1)%251);
    }
    const unsigned count = report ? 32u : 2u;
    for (unsigned r=0; ok && r<(report ? 3u : 1u); ++r) {
        uint64_t start,end;
        const uint64_t data = meter->bytes[1], ctrl = meter->bytes[0];
        if (!sample_ms(&start)) { ok = 0; break; }
        for (unsigned i=0; ok && i<count; ++i) ok = swap_once(&t,report);
        ok = ok && sample_ms(&end) && end >= start && t.committed == (r+1)*count &&
             meter->bytes[0] == ctrl+count*64u && meter->bytes[1] == data+count*2103296u;
        if (ok && report) ok = printf("round %u %llu\n",r,(unsigned long long)(end-start)) > 0 &&
                              !fflush(stdout);
    }
    for (unsigned i=0; i<2; ++i) {
        if (t.slots[i] && !wipe_slot(t.slots[i])) ok = 0;
        free(t.slots[i]);
    }
    return ok;
}

static int hold_control(struct swap_trial *t, struct deadline limit, unsigned sender,
                        void *bytes, size_t size)
{
    const int tx = t->role == sender;
    return channels_open(t->f) &&
           io(limit,t->meter,0,tx ? t->f.cw : t->f.cr,bytes,size,tx);
}

static int hold_signal(struct swap_trial *t, struct deadline limit, unsigned op,
                       unsigned sender, unsigned event)
{
    const struct ping want = packet(t->generation,op,sender,event);
    struct ping wire = want;
    return hold_control(t,limit,sender,&wire,sizeof wire) && !memcmp(&wire,&want,sizeof want);
}

static int reject_phase(struct swap_trial *t, struct deadline limit, unsigned ticket,
                        unsigned event)
{
    const unsigned ref = supervisor_ticket(ticket,event);
    const struct cf_completion failed = {cf_encode32(ref),cf_encode32(event),cf_encode32(0)};
    struct cf_completion wire = failed;
    if (!ref || cf_consume(event,ref,failed,1) ||
        !io(limit,NULL,0,t->command,&wire,sizeof wire,1)) return 0;
    const int left = wait_ms(limit);
    struct pollfd reply = {t->reply,POLLIN,0};
    unsigned char phase;
    return left && poll(&reply,1,left) == 1 && reply.revents == POLLHUP &&
           read(t->reply,&phase,1) == 0 && wait_ms(limit) > 0;
}

static int reject_slot(struct swap_trial *t, struct deadline limit, unsigned ticket)
{
    return reject_phase(t,limit,ticket,CF_VERIFIED);
}

static int hold_exchange(struct swap_trial *t, unsigned ticket, int report)
{
    unsigned char *slot = t->slots[0];
    const int owner = t->role == 1;
    struct deadline limit = {0,75000};
    char expected[64], reply[64];
    const struct fixture spec = {2097152,expected,UINT32_MAX};
    const struct trial_key put = {t->generation,513,2097152};
    const struct trial_key get = {t->generation,514,2097152};
    if (!sample_ms(&limit.start)) return 0;
    if (owner && (getrandom(slot,put.total,0) != put.total ||
                  !hash_buffer(limit,slot,put.total,expected))) return 0;
    if (!hold_control(t,limit,1,expected,sizeof expected) ||
        !object_exchange(t->f,t->meter,slot,put,spec,owner,report)) return 0;
    if (owner) {
        if (!wipe_slot(slot)) return 0;
        unsigned char local[8192];
        for (unsigned i=0; i<sizeof local; ++i) local[i] = (unsigned char)(i%251u);
        if (!verified(limit,local,fixtures[0])) return 0;
    }
    if (!confirm_step(t,limit,ticket,CF_REQUEST_RESERVED,CF_RECEIVING) ||
        !hold_signal(t,limit,get.op,1,1)) return 0;
    const uint64_t before = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (!owner && !hash_buffer(limit,slot,get.total,reply)) return 0;
    if (!hold_signal(t,limit,get.op,2,get.total) || !hold_control(t,limit,2,reply,sizeof reply) ||
        memcmp(expected,reply,64)) return 0;
    struct pollfd pending = {t->f.dr,POLLIN,0};
    if (owner && poll(&pending,1,0) != 0) return 0;
    const uint64_t held = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (held != before) return 0;
    const unsigned phase = withheld_step(1,get.op,0,1);
    if (phase != 2 || !hold_signal(t,limit,get.op,1,2) ||
        !object_exchange(t->f,t->meter,slot,get,spec,!owner,report)) return 0;
    const uint64_t after = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (after < before || after-before != 2103296) return 0;
    const int corrupt = report == 10 || report == 11;
    if (owner && report == 10) slot[get.total-1] ^= 1u;
    if (owner && report == 11) {
        unsigned char *target = slot+page_offset(511);
        if (!memcmp(target,slot,4096)) return 0;
        memcpy(target,slot,4096);
    }
    char observed[64];
    const int hashed = hash_buffer(limit,slot,get.total,observed);
    const unsigned action = slot_action(hashed != 0,hashed && !memcmp(observed,expected,64));
    if (corrupt) {
        if (action != (owner ? 2u : 1u) || !hold_signal(t,limit,get.op,2,6) ||
            withheld_step(phase,get.op,get.total,0)) return 0;
        if (owner && (!reject_slot(t,limit,ticket) || !wipe_slot(slot))) return 0;
        if (!hold_signal(t,limit,get.op,1,7)) return 0;
        if (!owner && (!reject_slot(t,limit,ticket) || !wipe_slot(slot))) return 0;
        if (!hold_signal(t,limit,get.op,2,8)) return 0;
        if (report == 11) return printf("wrong-page 514 511 2097152 0 0\n") > 0;
        return printf("corrupt 514 1 0 0\n") > 0;
    }
    if (action != 1) return 0;
    const unsigned done = withheld_step(phase,get.op,get.total,1);
    if (done != 3 || withheld_step(done,get.op,get.total,1) ||
        !confirm_step(t,limit,ticket,CF_VERIFIED,CF_PREPARED) ||
        !confirm_step(t,limit,ticket,CF_COMMITTED,CF_SETTLING) ||
        !wipe_slot(slot) || !hold_signal(t,limit,get.op,2,3) ||
        !confirm_step(t,limit,ticket,CF_SETTLED,CF_IDLE)) return 0;
    /* Both peers must reach idle before either can close its streams. */
    if (!hold_signal(t,limit,get.op,1,4) || !hold_signal(t,limit,get.op,2,5)) return 0;
    return !report || printf("withhold 514 0 2097152 1\n") > 0;
}

static int withheld_trial(struct streams f, struct meter *meter, unsigned role,
                          unsigned generation, int report, int command, int reply)
{
    struct swap_trial t = {f,meter,generation,role,0,0,{malloc(2097152),NULL},command,reply};
    if (!t.slots[0]) return 0;
    const uint64_t ctrl = meter->bytes[0], data = meter->bytes[1];
    const uint64_t replies = meter->received[0], incoming = meter->received[1];
    const int ok = hold_exchange(&t,report ? 1u : 3u,report);
    const int cleared = wipe_slot(t.slots[0]);
    free(t.slots[0]);
    return ok && cleared && meter->bytes[0] >= ctrl && meter->bytes[1] >= data &&
           meter->received[0] >= replies && meter->received[1] >= incoming &&
           held_balance(meter->bytes[1]-data,meter->received[1]-incoming,
                        meter->bytes[0]-ctrl,meter->received[0]-replies);
}

/* Inject a stale payload under a current header. No positive receipt is sent. */
static int stale_payload(struct swap_trial *t, struct deadline limit,
                         struct trial_key key, const char original[64], const char current[64])
{
    const int tx = t->role == 2;
    unsigned char *slot = t->slots[0];
    if (tx)
        for (uint32_t i=0; i<key.total; ++i) slot[i] ^= 255u;
    uint32_t pos = 0;
    while (pos < key.total) {
        struct span_header h = make_span(key,pos);
        const int fd = tx ? t->f.dw : t->f.dr;
        if (!channels_open(t->f) || !io(limit,t->meter,1,fd,&h,sizeof h,tx)) return 0;
        const uint32_t end = propose_span(key,pos,h);
        if (end <= pos || end > key.total || end-pos != 16384 ||
            !io(limit,t->meter,1,fd,slot+pos,end-pos,tx)) return 0;
        if (end == key.total) {
            if (tx) return 1;
            char actual[64];
            if (!hash_buffer(limit,slot,key.total,actual) ||
                !old_content(key.op,end,1,!memcmp(original,actual,64),!memcmp(current,actual,64)) ||
                finish_span(key,pos,end,end-pos,0)) return 0;
            return wipe_slot(slot);
        }
        if (finish_span(key,pos,end,end-pos,0) != 1) return 0;
        pos = end;
    }
    return 0;
}

static int old_exchange(struct swap_trial *t, int payload)
{
    const int owner = t->role == 1;
    struct deadline limit = {0,45000};
    const struct trial_key put = {t->generation,515,2097152};
    const struct trial_key get = {t->generation,516,2097152};
    unsigned char *slot = t->slots[0];
    char expected[64], original[64] = {0};
    const struct fixture spec = {put.total,expected,UINT32_MAX};
    if (!sample_ms(&limit.start)) return 0;
    if (owner) {
        if (getrandom(slot,put.total,0) != put.total ||
            (payload && !hash_buffer(limit,slot,put.total,original))) return 0;
        for (uint32_t i=0; i<put.total; ++i) slot[i] ^= 255u;
        if (!hash_buffer(limit,slot,put.total,expected)) return 0;
    }
    if (!hold_control(t,limit,1,expected,sizeof expected) ||
        !object_exchange(t->f,t->meter,slot,put,spec,owner,1) ||
        (owner && !wipe_slot(slot)) ||
        !confirm_step(t,limit,1,CF_REQUEST_RESERVED,CF_RECEIVING) ||
        !hold_signal(t,limit,get.op,1,2)) return 0;
    struct span_header header = make_span(get,0);
    if (propose_span(get,0,header) != 16384) return 0;
    if (payload) {
        if (!stale_payload(t,limit,get,original,expected)) return 0;
    } else {
        struct span_header bad = header;
        bad.word[7] = cf_encode32(1);
        if (!owner) header = bad;
        if (!io(limit,t->meter,1,owner ? t->f.dr : t->f.dw,&header,sizeof header,!owner) ||
            memcmp(&bad,&header,sizeof bad) || propose_span(get,0,header)) return 0;
    }
    if (owner && !reject_slot(t,limit,1)) return 0;
    if (!hold_signal(t,limit,get.op,1,3)) return 0;
    if (!owner && (!reject_slot(t,limit,1) || !wipe_slot(slot))) return 0;
    return hold_signal(t,limit,get.op,2,4);
}

static int old_trial(struct streams f, struct meter *m, unsigned role,
                     unsigned generation, int command, int reply, int payload)
{
    if (role != 1 && role != 2) return 0;
    struct swap_trial t = {f,m,generation,role,0,0,{malloc(2097152),NULL},command,reply};
    if (!t.slots[0]) return 0;
    const int ok = old_exchange(&t,payload);
    const int cleared = wipe_slot(t.slots[0]);
    free(t.slots[0]);
    const unsigned ctrl[] = {3344,3280}, data[] = {2106544,payload ? 2106544u : 3296u};
    return ok && cleared && m->bytes[0] == ctrl[role-1] && m->bytes[1] == data[role-1] &&
           m->received[0] == ctrl[2-role] && m->received[1] == data[2-role] &&
           (payload ? puts("old-content 516 2 1 2097152 0 0") :
                      puts("old-version 516 2 1 48 0 0")) >= 0;
}

static int expect_eof(struct deadline limit, int fd)
{
    unsigned char extra;
    struct pollfd event = {fd,POLLIN,0};
    const int left = wait_ms(limit);
    return left && poll(&event,1,left) == 1 && (event.revents & (POLLIN|POLLHUP)) &&
           !(event.revents & (POLLERR|POLLNVAL)) && read(fd,&extra,1) == 0 && wait_ms(limit);
}

/* Deliberately use just the control lane after closing the data writer. */
static int abort_signal(struct swap_trial *t, struct deadline limit, unsigned sender)
{
    const int tx = sender == t->role;
    const struct ping expected = packet(t->generation,514,sender,0);
    struct ping wire = expected;
    return io(limit,t->meter,0,tx ? t->f.cw : t->f.cr,&wire,sizeof wire,tx) &&
           !memcmp(&wire,&expected,sizeof wire);
}

static int interrupted_exchange(struct swap_trial *t, unsigned truncated)
{
    const int tx = t->role == 1;
    const int fd = tx ? t->f.dw : t->f.dr;
    const struct trial_key key = {t->generation,514,2097152};
    char original[64], retained[64];
    struct deadline limit = {0,45000};
    if (!sample_ms(&limit.start)) return 0;
    unsigned char *const old = t->slots[0], *const staged = t->slots[1];
    for (unsigned i=0; i<key.total; ++i) old[i] = cut_marker(i,t->role);
    if (!hash_buffer(limit,old,key.total,original) ||
        !confirm_step(t,limit,1,CF_REQUEST_RESERVED,CF_RECEIVING) ||
        !hold_signal(t,limit,key.op,2,1)) return 0;
    const uint64_t before = tx ? t->meter->bytes[1] : t->meter->received[1];
    uint32_t pos = 0;
    for (unsigned i=0; i<64; ++i) {
        struct span_header h = make_span(key,pos);
        if (!io(limit,t->meter,1,fd,&h,sizeof h,tx)) return 0;
        const uint32_t end = propose_span(key,pos,h);
        if (end <= pos || end-pos != 16384 || end > key.total) return 0;
        const uint32_t n = i == 63 && truncated ? 16383u : 16384u;
        const int complete = io(limit,t->meter,1,fd,(tx ? old : staged)+pos,tx ? n : 16384u,tx);
        if (complete != (tx || n == 16384) ||
            finish_span(key,pos,end,n,0) != (n == 16384 ? 1u : 0u)) return 0;
        pos += n;
    }
    const uint64_t after = tx ? t->meter->bytes[1] : t->meter->received[1];
    if (after < before || pos != cut_offset(truncated)) return 0;
    if (tx) {
        if (shutdown(fd,SHUT_WR) && (errno != ENOTSOCK || close(fd))) return 0;
        if (!abort_signal(t,limit,2)) return 0;
    } else {
        if (!expect_eof(limit,fd)) return 0;
        for (unsigned i=0; i<pos; ++i) if (staged[i] != cut_marker(i,1)) return 0;
        for (unsigned i=pos; i<key.total; ++i) if (staged[i]) return 0;
    }
    if (!cut_observed(truncated,pos,after-before,1) || withheld_step(2,key.op,pos,1) ||
        !reject_slot(t,limit,1) || !wipe_slot(staged) || !hash_buffer(limit,old,key.total,retained) ||
        memcmp(original,retained,64)) return 0;
    for (unsigned i=0; i<key.total; ++i) if (old[i] != cut_marker(i,t->role)) return 0;
    if (!tx && !abort_signal(t,limit,2)) return 0;
    if (!abort_signal(t,limit,1)) return 0;
    return printf("cut 514 %u %" PRIu64 " 0 0\n",pos,after-before) > 0;
}

static int missed_reply(struct swap_trial *t, struct deadline limit, unsigned retry)
{
    struct pollfd pending = {t->f.cr,POLLIN,0};
    if (t->role == 1 && (wait_ms(limit) <= 50 || poll(&pending,1,50) != 0)) return 0;
    return hold_signal(t,limit,1,1,retry);
}

static int recover_reply(struct swap_trial *t, struct deadline limit, int mode)
{
    const unsigned g = t->generation;
    unsigned state = CF_PAIR_PREPARED, releases = 0;
    for (unsigned event=CF_PROMISE; event<=CF_SETTLE; ++event) {
        /* The coordinator publishes before announcing the new locations.
           For promise and settlement the provider advances first. */
        const int first = t->role == (event == CF_PUBLISH ? 1u : 2u);
        if (event != CF_PUBLISH && !hold_signal(t,limit,1,1,event)) return 0;
        for (int turn=1; turn>=0; --turn) {
            if (first == turn) {
                unsigned next = cf_decision(g,1,g,1,state,event);
                if (next != state+1) return 0;
                state = next;
                if (state == CF_PROMISED && !confirm_step(t,limit,1,CF_COMMITTED,CF_SETTLING)) return 0;
                if (state == CF_PUBLISHED) {
                    if (t->committed) return 0;
                    for (unsigned i=0; i<2097152; ++i)
                        if (t->slots[0][i] != cut_marker(i,t->role) ||
                            t->slots[1][i] != cut_marker(i,3u-t->role)) return 0;
                    t->committed = 1;
                }
                if (state == CF_PAIR_SETTLED) {
                    if (!wipe_slot(t->slots[0]) || !confirm_step(t,limit,1,CF_SETTLED,CF_IDLE)) return 0;
                    ++releases;
                }
            }
            if (!turn) break;
            if ((mode == 18 && event == CF_PROMISE) || (mode == 19 && event == CF_SETTLE)) {
                const unsigned retry = mode == 18 ? CF_QUERY : CF_SETTLE;
                if (!missed_reply(t,limit,retry) ||
                    (t->role == 2 && cf_decision(g,1,g,1,state,retry) != state)) return 0;
            }
            if (event == CF_PUBLISH) {
                if (!hold_signal(t,limit,1,1,event)) return 0;
            } else if (!hold_signal(t,limit,1,2,event+1)) return 0;
        }
        if (event == CF_PUBLISH && !hold_signal(t,limit,1,2,CF_PUBLISHED)) return 0;
    }
    if (state != CF_PAIR_SETTLED || t->committed != 1 || releases != 1 ||
        cf_decision(g,1,g-1,1,state,CF_QUERY)) return 0;
    for (unsigned i=0; i<2097152; ++i)
        if (t->slots[0][i] || t->slots[1][i] != cut_marker(i,3u-t->role)) return 0;
    if (!hold_signal(t,limit,1,1,5) || !hold_signal(t,limit,1,2,5)) return 0;
    const struct meter *m = t->meter;
    return m->bytes[0] == (t->role == 1 ? 3424u : 3408u) &&
           m->received[0] == (t->role == 1 ? 3408u : 3424u) &&
           m->bytes[1] == 2106544 && m->received[1] == 2106544 &&
           printf("recovery %s %u %u %u\n",mode == 18 ? "lost-promise" : "lost-settlement",
                  t->committed,releases,state) > 0;
}

static int decision_eof(struct swap_trial *t, struct deadline limit, int publish)
{
    const unsigned g = t->generation;
    unsigned state = CF_PAIR_PREPARED;
    if (!hold_signal(t,limit,1,1,CF_PROMISE)) return 0;
    if (t->role == 2 || publish) {
        if (publish && t->role == 1 && !hold_signal(t,limit,1,2,CF_PROMISED)) return 0;
        state = cf_decision(g,1,g,1,state,CF_PROMISE);
        if (state != CF_PROMISED || !confirm_step(t,limit,1,CF_COMMITTED,CF_SETTLING)) return 0;
        if (publish && t->role == 2 && !hold_signal(t,limit,1,2,CF_PROMISED)) return 0;
    }
    if (publish) {
        if (t->role == 2 && !hold_signal(t,limit,1,1,CF_PUBLISH)) return 0;
        for (unsigned i=0; i<2097152; ++i)
            if (t->slots[0][i] != cut_marker(i,t->role) ||
                t->slots[1][i] != cut_marker(i,3u-t->role)) return 0;
        state = cf_decision(g,1,g,1,state,CF_PUBLISH);
        if (state != CF_PUBLISHED) return 0;
        t->committed = 1;
        if (t->role == 1 && !hold_signal(t,limit,1,1,CF_PUBLISH)) return 0;
    }
    /* Test-only barrier, outside the decision sequence. */
    if (!hold_signal(t,limit,515,2,0)) return 0;
    if (t->role == 1) {
        if (shutdown(t->f.dw,SHUT_WR) && (errno != ENOTSOCK || close(t->f.dw))) return 0;
    } else if (!expect_eof(limit,t->f.dr)) return 0;
    if (!reject_phase(t,limit,1,state == CF_PAIR_PREPARED ? CF_PREPARED : CF_SETTLING)) return 0;
    unsigned states[2];
    for (unsigned sender=2; sender; --sender) {
        const int tx = sender == t->role;
        struct ping record = packet(g,1,sender,state);
        if (!io(limit,t->meter,0,tx ? t->f.cw : t->f.cr,&record,sizeof record,tx) ||
            cf_decode32(record.generation) != g || cf_decode32(record.seq) != 1 ||
            cf_decode32(record.sender) != sender) return 0;
        states[sender-1] = cf_decode32(record.lane);
    }
    if (retained_pair(states[0],states[1],1) != (publish ? 2u : 1u) ||
        t->committed != (unsigned)publish) return 0;
    for (unsigned i=0; i<2097152; ++i)
        if (t->slots[0][i] != cut_marker(i,t->role) ||
            t->slots[1][i] != cut_marker(i,3u-t->role)) return 0;
    const unsigned control = publish ? 3392u : 3376u;
    return t->meter->bytes[0] == control && t->meter->received[0] == control &&
           t->meter->bytes[1] == 2106544 && t->meter->received[1] == 2106544 &&
           printf("quarantine %u %u %u 0\n",states[0],states[1],t->committed) > 0;
}

static int decision_trial(struct swap_trial *t, int mode)
{
    const int prepared = mode != 16;
    struct deadline limit = {0,75000};
    unsigned char *const old = t->slots[0], *const stage = t->slots[1];
    char original[64], retained[64];
    if (!sample_ms(&limit.start)) return 0;
    for (unsigned i=0; i<2097152; ++i) old[i] = cut_marker(i,t->role);
    if (!hash_buffer(limit,old,2097152,original)) return 0;
    if (prepared) {
        if (!confirm_step(t,limit,1,CF_REQUEST_RESERVED,CF_RECEIVING)) return 0;
        for (unsigned sender=1; sender<=2; ++sender) {
            const int tx = sender == t->role;
            char expected[64];
            if (tx) memcpy(expected,original,64);
            const struct trial_key key = {t->generation,swap_op(1,sender),2097152};
            const struct fixture spec = {key.total,expected,UINT32_MAX};
            if (!hold_control(t,limit,sender,expected,sizeof expected) ||
                !object_exchange(t->f,t->meter,tx ? old : stage,key,spec,tx,1)) return 0;
        }
        for (unsigned i=0; i<2097152; ++i)
            if (stage[i] != cut_marker(i,3u-t->role)) return 0;
        if (!confirm_step(t,limit,1,CF_VERIFIED,CF_PREPARED)) return 0;
    }
    const unsigned phase = prepared ? CF_PREPARED : CF_IDLE;
    if (!hold_signal(t,limit,514,1,phase) || !hold_signal(t,limit,514,2,phase)) return 0;
    if (mode == 18 || mode == 19) return recover_reply(t,limit,mode);
    if (mode == 20 || mode == 21) return decision_eof(t,limit,mode == 21);
    if (t->role == 1) {
        if (shutdown(t->f.dw,SHUT_WR) && (errno != ENOTSOCK || close(t->f.dw))) return 0;
        if (!abort_signal(t,limit,2)) return 0;
    } else if (!expect_eof(limit,t->f.dr)) return 0;
    const struct meter *m = t->meter;
    if (m->bytes[1] < 3248 || m->received[1] < 3248 ||
        abort_class(phase,t->committed,1,m->bytes[1]-3248,m->received[1]-3248) !=
        (prepared ? 2u : 1u) || !reject_phase(t,limit,1,phase) ||
        !wipe_slot(stage) || !hash_buffer(limit,old,2097152,retained) ||
        memcmp(original,retained,64)) return 0;
    for (unsigned i=0; i<2097152; ++i) if (old[i] != cut_marker(i,t->role)) return 0;
    if (t->role == 2 && !abort_signal(t,limit,2)) return 0;
    if (!abort_signal(t,limit,1)) return 0;
    const unsigned control = prepared ? 3360u : 3280u;
    return m->bytes[0] == control && m->received[0] == control &&
           printf("abort %u %u 0 0\n",phase,prepared ? 2097152u : 0u) > 0;
}

static int interrupted_trial(struct streams f, struct meter *m, unsigned role,
                             unsigned generation, int command, int reply, int mode)
{
    struct swap_trial t = {f,m,generation,role,0,0,{malloc(2097152),calloc(1,2097152)},command,reply};
    int ok = t.slots[0] && t.slots[1] &&
             (mode < 16 ? interrupted_exchange(&t,mode == 15) : decision_trial(&t,mode));
    if (!ok) fprintf(stderr,"cut failed tx=%" PRIu64 " rx=%" PRIu64 "\n",
                     m->bytes[1],m->received[1]);
    for (unsigned i=0; i<2; ++i) {
        if (t.slots[i] && (i || !ok || (mode != 18 && mode != 19)) && !wipe_slot(t.slots[i])) ok = 0;
        free(t.slots[i]);
    }
    return ok;
}

struct sparse_digest { unsigned char original[32], updated[32]; };
_Static_assert(sizeof(struct sparse_digest)*768 == 49152, "manifest bytes");

static int binary_digest(struct deadline limit, const unsigned char *p, unsigned char result[32])
{
    if (!wait_ms(limit)) return 0;
    typedef unsigned char *(*sha_fn)(const unsigned char *, size_t, unsigned char *);
    void *lib = dlopen("libcrypto.so.3",RTLD_NOW|RTLD_LOCAL);
    if (!lib) return 0;
    void *symbol = dlsym(lib,"SHA256");
    sha_fn digest = NULL;
    _Static_assert(sizeof digest == sizeof symbol, "Linux function pointer ABI");
    memcpy(&digest,&symbol,sizeof digest);
    const int ok = digest && digest(p,2097152,result) == result;
    return !dlclose(lib) && ok && wait_ms(limit);
}

static int sparse_generate(unsigned slots, struct swap_trial *t, struct deadline limit,
                           unsigned char *p, struct sparse_digest *d, unsigned block)
{
    if ((slots != 384 && slots != 1536) || block >= 2*slots) return 0;
    if (t->role == 1) {
        if (getrandom(p,2097152,0) != 2097152 || !binary_digest(limit,p,d->original)) return 0;
        for (unsigned j=0; j<2097152; ++j) p[j] ^= 255u;
        if (!binary_digest(limit,p,d->updated)) return 0;
        for (unsigned j=0; j<2097152; ++j) p[j] ^= 255u;
    }
    for (unsigned v=1; v<=2; ++v) {
        const struct ping expected = packet(t->generation,block,v,manifest_offset(slots,block,v));
        struct ping header = expected;
        if (!hold_control(t,limit,1,&header,sizeof header) ||
            memcmp(&header,&expected,sizeof header)) return 0;
    }
    return hold_control(t,limit,1,d,sizeof *d) && memcmp(d->original,d->updated,32);
}

static int sparse_check(struct deadline limit, unsigned char *p, const unsigned char *expected)
{
    unsigned char actual[32];
    const int ok = binary_digest(limit,p,actual) && !memcmp(actual,expected,sizeof actual);
    explicit_bzero(actual,sizeof actual);
    return ok;
}

static int sparse_update(struct deadline limit, unsigned char *p, const struct sparse_digest *d)
{
    if (!sparse_check(limit,p,d->original)) return 0;
    for (unsigned j=0; j<2097152; ++j) p[j] = (unsigned char)(255u-p[j]);
    return sparse_check(limit,p,d->updated);
}

static int pool_move(struct swap_trial *t, struct deadline limit, unsigned char *p,
                     struct pool_key k, const unsigned char *expected)
{
    const int tx = t->role == k.sender;
    const unsigned ref = pool_wire(k.slots,k.operation,k.sender);
    if (!ref || (tx && !sparse_check(limit,p,expected))) return 0;
    const int fd = tx ? t->f.dw : t->f.dr;
    for (unsigned pos=0; pos<2097152; pos+=16384) {
        struct span_header frame = pool_span(k,pos);
        if (!channels_open(t->f) || !io(limit,t->meter,1,fd,&frame,sizeof frame,tx)) return 0;
        const unsigned end = pool_end(k,pos,frame);
        if (end != pos+16384 || !io(limit,t->meter,1,fd,p+pos,16384,tx)) return 0;
        const unsigned last = end == 2097152;
        if (last && !tx && !sparse_check(limit,p,expected)) return 0;
        if (cf_receipt_result((struct cf_receipt){ref,pos,end,2097152,ref,16384,1,
            (unsigned)channels_open(t->f),1,last}) != 1u+last) return 0;
        /* One control writer per receiver, one reader per sender. */
        const unsigned credit = t->meter->credit;
        if (credit && !(end%(credit == 2 ? 524288u : 262144u))) {
            const uint32_t tag = k.attempt == 4 ? read_ack(ref,end) :
                                 credit == 2 ? half_ack(ref,end) : credit_ack(ref,end);
            if (!tag || !hold_signal(t,limit,ref,3u-k.sender,tag)) return 0;
        }
    }
    return 1;
}

static int sparse_run(struct swap_trial *t, unsigned char **scratch, unsigned barrier)
{
    const unsigned ops[] = {17,384,388,615,769};
    const unsigned slots[] = {0,1,0,1,1};
    const int owner = t->role == 1;
    struct sparse_digest u[2], v[2];
    struct deadline limit = {0,180000};
    if (!sample_ms(&limit.start)) return 0;
    for (unsigned j=0; j<2; ++j)
        if (!sparse_generate(384,t,limit,t->slots[j],&u[j],j ? 230u : 3u)) return 0;
    unsigned cursor = 1;
    for (unsigned i=0; i<5; ++i) {
        const unsigned op = ops[i], j = i == 4 && !owner ? 0u : slots[i];
        unsigned char *old = t->slots[j];
        if (owner && i == 2)
            for (unsigned h=0; h<2; ++h)
                if (!sparse_update(limit,t->slots[h],&u[h])) return 0;
        if (owner && i == 4)
            for (unsigned h=0; h<2; ++h)
                if (!sparse_check(limit,t->slots[h],v[h].updated)) return 0;
        if (!confirm_step(t,limit,cursor,CF_REQUEST_RESERVED,CF_RECEIVING)) return 0;
        struct pool_key k = {t->generation,11,3,7,1,op,1,384};
        if (i < 2) {
            if (!sparse_generate(384,t,limit,*scratch,&v[j],pool_block(384,op,1)) ||
                !pool_move(t,limit,owner ? *scratch : old,k,v[j].original)) return 0;
        } else {
            const unsigned char *out = i == 4 ? v[1].updated : u[j].updated;
            const unsigned char *in = i == 4 ? u[0].updated : v[j].original;
            if (!pool_move(t,limit,owner ? old : *scratch,k,out)) return 0;
            k.sender = 2;
            if (!pool_move(t,limit,owner ? *scratch : old,k,in)) return 0;
        }
        if (!confirm_step(t,limit,cursor,CF_VERIFIED,CF_PREPARED) ||
            !hold_signal(t,limit,op,1,CF_PROMISE) || !hold_signal(t,limit,op,2,CF_PROMISED) ||
            !confirm_step(t,limit,cursor,CF_COMMITTED,CF_SETTLING)) return 0;
        if (owner && i >= 2) {
            t->slots[j] = *scratch;
            *scratch = old;
        }
        if (!hold_signal(t,limit,op,1,CF_PUBLISH)) return 0;
        if (!owner && i >= 2) {
            t->slots[j] = *scratch;
            *scratch = old;
        }
        if (!wipe_slot(*scratch) || !hold_signal(t,limit,op,2,CF_PAIR_SETTLED) ||
            !confirm_step(t,limit,cursor,CF_SETTLED,CF_IDLE)) return 0;
        if (owner && i >= 2 && i < 4 && !sparse_update(limit,t->slots[j],&v[j])) return 0;
        cursor = sparse_step(cursor,op,1);
        if (!cursor) return 0;
    }
    if (cursor != 6 || !sparse_check(limit,t->slots[0],owner ? v[0].updated : v[1].updated) ||
        !sparse_check(limit,t->slots[1],owner ? u[0].updated : u[1].updated) ||
        !hold_signal(t,limit,769,1,6) || !hold_signal(t,limit,769,2,6)) return 0;
    const struct meter *m = t->meter;
    return m->bytes[0] == barrier+(owner ? 3808u : 3424u) &&
           m->received[0] == barrier+(owner ? 3424u : 3808u) &&
           m->bytes[1] == (owner ? 10519728u : 6313136u) &&
           m->received[1] == (owner ? 6313136u : 10519728u);
}

static int sparse_trial(struct streams f, struct meter *m, unsigned role, unsigned generation,
                        int command, int reply)
{
    unsigned char *p = calloc(3,2097152);
    if (!p) return 0;
    struct swap_trial t = {f,m,generation,role,0,0,{p,p+2097152},command,reply};
    unsigned char *scratch = p+4194304;
    int ok = sparse_run(&t,&scratch,0);
    for (unsigned j=0; j<3; ++j) if (!wipe_slot(p+j*2097152)) ok = 0;
    free(p);
    return ok && puts("sparse 5 400 3 230 767") >= 0;
}

struct pool_transfer {
    struct swap_trial *trial;
    struct deadline limit;
    unsigned char *address;
    struct pool_key key;
    const unsigned char *digest;
    int ok;
    uint64_t blocked;
};

static void *receive_pool(void *arg)
{
    struct pool_transfer *rx = arg;
    waits = (struct poll_times){0};
    rx->ok = pool_move(rx->trial,rx->limit,rx->address,rx->key,rx->digest);
    rx->blocked = waits.lane[1];
    return NULL;
}

static int exchange_pool(unsigned slots, struct swap_trial *t, struct deadline limit, unsigned op,
                         unsigned char *old, unsigned char *scratch, const unsigned char *out,
                         const unsigned char *in, uint64_t *blocked)
{
    const struct pool_key key = {t->generation,11,3,7,1,op,t->role,slots};
    struct pool_transfer rx = {t,limit,scratch,key,in,0,0};
    rx.key.sender = 3u-t->role;
    pthread_t thread;
    if (pthread_create(&thread,NULL,receive_pool,&rx)) return 0;
    const int sent = pool_move(t,limit,old,key,out);
    if (pthread_join(thread,NULL)) _exit(3);
    *blocked = rx.blocked;
    return sent && rx.ok;
}

/* The kernel masks PFNs for the unprivileged worker. Only status bits
 * are inspected. Do not export virtual or physical addresses. */
static int scan_pool(unsigned slots, const unsigned char *base, unsigned checkpoint)
{
    if (slots == 384) return 1;
    if (slots != 1536 || (uintptr_t)base%4096) return 0;
    int fd = open("/proc/self/pagemap",O_RDONLY|O_CLOEXEC);
    if (fd < 0) return 0;
    uint64_t entries[512];
    unsigned cursor = 0;
    while (cursor < 802816) {
        const off_t off = (off_t)page_file_offset((uintptr_t)base,cursor);
        const ssize_t bytes = pread(fd,entries,sizeof entries,off);
        if (bytes != (ssize_t)sizeof entries) break;
        unsigned count = 0;
        while (count < 512 && page_present(entries[count])) ++count;
        cursor = page_advance(cursor,count);
        if (!cursor) break;
    }
    explicit_bzero(entries,sizeof entries);
    return !close(fd) && cursor == 802816 && printf("pages %u %u\n",checkpoint,cursor) > 0;
}

static int calibration_run(unsigned slots, struct swap_trial *t, unsigned char *base, unsigned n,
                           struct deadline limit)
{
    if ((slots != 384 && slots != 1536) || (n != 8 && n != 96)) return 0;
    struct sparse_digest u[96], v[96];
    unsigned char *stable[96], *scratch = base+(size_t)slots*2097152;
    const int owner = t->role == 1;
    for (unsigned i=0; i<n; ++i) {
        const unsigned slot = owner ? i : matched_fill(slots,i)-1u;
        if (slot >= slots) return 0;
        stable[i] = base+slot*2097152u;
        if (!sparse_generate(slots,t,limit,stable[i],&u[i],i)) return 0;
    }
    unsigned cursor = 1;
    for (unsigned pass=0; pass<2; ++pass) {
        if (pass && owner)
            for (unsigned i=0; i<n; ++i)
                if (!sparse_update(limit,stable[i],&u[i])) return 0;
        if (!hold_signal(t,limit,pass+1,1,9) || !hold_signal(t,limit,pass+1,2,9)) return 0;
        uint64_t group = 0;
        for (unsigned i=0; i<n; ++i) {
            const unsigned op = pass ? matched_swap(slots,i) : matched_fill(slots,i);
            uint64_t started,finished,blocked = 0;
            if (!sample_ms(&started)) return 0;
            const uint32_t left = remaining(limit.start,started,limit.budget);
            if (!left) return 0;
            const struct deadline operation = {started,left < 75000 ? left : 75000};
            if (!(i%32)) group = started;
            waits = (struct poll_times){0};
            if (!confirm_ticket(t,operation,full_ticket(slots,cursor,2),CF_REQUEST_RESERVED,CF_RECEIVING)) return 0;
            if (!pass) {
                const struct pool_key key = {t->generation,11,3,7,1,op,1,slots};
                if (!sparse_generate(slots,t,operation,scratch,&v[i],pool_block(slots,op,1)) ||
                    !pool_move(t,operation,owner ? scratch : stable[i],key,v[i].original)) return 0;
            } else if (!exchange_pool(slots,t,operation,op,stable[i],scratch,
                                       owner ? u[i].updated : v[i].original,
                                       owner ? v[i].original : u[i].updated,&blocked)) return 0;
            if (!confirm_ticket(t,operation,full_ticket(slots,cursor,3),CF_VERIFIED,CF_PREPARED) ||
                !hold_signal(t,operation,op,1,CF_PROMISE) || !hold_signal(t,operation,op,2,CF_PROMISED) ||
                !confirm_ticket(t,operation,full_ticket(slots,cursor,4),CF_COMMITTED,CF_SETTLING)) return 0;
            unsigned char *old = stable[i];
            if (pass && owner) { stable[i] = scratch; scratch = old; }
            if (!hold_signal(t,operation,op,1,CF_PUBLISH)) return 0;
            if (pass && !owner) { stable[i] = scratch; scratch = old; }
            if (!wipe_slot(scratch) || !hold_signal(t,operation,op,2,CF_PAIR_SETTLED) ||
                !confirm_ticket(t,operation,full_ticket(slots,cursor,5),CF_SETTLED,CF_IDLE)) return 0;
            if (pass && owner && !sparse_update(operation,stable[i],&v[i])) return 0;
            if (((i+1)%32 == 0 || i+1 == n) && !scan_pool(slots,base,pass*n+i+1)) return 0;
            cursor = calibration_step(slots,n,cursor,op,1);
            if (!cursor || !sample_ms(&finished) || finished < started || started < group || !wait_ms(operation) ||
                printf("cal %u %u %u %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                       pass,i,op,finished-started,finished-group,waits.lane[1],blocked,waits.sleep) < 0)
                return 0;
        }
        for (unsigned i=0; i<n; ++i) {
            const unsigned char *expected = pass ? (owner ? v[i].updated : u[i].updated) :
                                          (owner ? u[i].original : v[i].original);
            if (!sparse_check(limit,stable[i],expected)) return 0;
        }
    }
    const struct meter *m = t->meter;
    const unsigned a = m->credit == 2 ? 320u : m->credit ? 384u : 256u;
    const unsigned b = m->credit == 2 ? 192u : m->credit ? 320u : 64u;
    return cursor == 2*n+1 && m->bytes[1] == 3248u+(owner ? 2u : 1u)*n*2103296u &&
           m->received[1] == 3248u+(owner ? 1u : 2u)*n*2103296u &&
           m->bytes[0] == 3296u+(owner ? a : b)*n &&
           m->received[0] == 3296u+(owner ? b : a)*n;
}

struct full_plan { uint32_t work, fill, swap, dependency, slots, credit, loss, withdraw, integrity, pages, latency; };
static struct full_plan plan;
static int local_fd = -1;
static struct reclaim_time timing;

static int stop_local(void)
{
    const unsigned char request = 1;
    return local_fd >= 0 && write(local_fd,&request,1) == 1 &&
        read(local_fd,&timing.stop,sizeof timing.stop) == (ssize_t)sizeof timing.stop &&
        stamp(&timing.last) && timing.last >= timing.stop &&
        timing.last-timing.stop <= 1000000000ULL;
}

static int full_barrier(struct swap_trial *t, struct deadline limit, unsigned step)
{
    return hold_signal(t,limit,step,1,10) && hold_signal(t,limit,step,2,10);
}

static int full_read(unsigned *cursor, unsigned phase, unsigned i, unsigned remote,
                     unsigned id, unsigned evict)
{
    if (id != cf_visit(plan.slots,phase,remote,i)) return 0;
    const struct cf_progress_record e = {3,*cursor,id,phase,2,evict,2*remote,1};
    *cursor = cf_progress(plan.slots,3,*cursor,e);
    return *cursor != 0;
}

static int trial_abort(const struct meter *m, struct deadline d, unsigned op, unsigned stage)
{
    uint64_t now;
    const uint64_t elapsed = sample_ms(&now) && now >= d.start ? now-d.start : UINT64_MAX;
    fprintf(stderr,"abort %u %u %u %" PRIu64 " %u %" PRIu64 " %" PRIu64 "\n",
            trial_failure(plan.slots,op,stage),op,stage,elapsed,d.budget,m->bytes[1],m->received[1]);
    return 0;
}

/* The read-only check uses its own attempt after both directories are sealed. */
static int dependency_read(struct swap_trial *t, struct deadline limit, unsigned phase,
                           unsigned char **stable, unsigned char *scratch,
                           const unsigned *directory, const struct sparse_digest *table)
{
    const unsigned slots = plan.slots;
    const int owner = t->role == 1;
    uint64_t start;
    if (!sample_ms(&start)) return 0;
    const uint32_t left = remaining(limit.start,start,limit.budget);
    const struct deadline d = {start,left < 30000 ? left : 30000};
    unsigned draw = 0;
    if (!d.budget || (owner && getrandom(&draw,sizeof draw,0) != sizeof draw)) return 0;
    if (owner) {
        const unsigned local = directory[0];
        if (local >= 2*slots || !sparse_check(d,stable[0],phase ? table[local].updated :
                                          table[local].original)) return 0;
    }
    struct ping request = packet(t->generation,draw,1,phase+1);
    if (!hold_control(t,d,1,&request,sizeof request)) return 0;
    draw = cf_decode32(request.seq);
    const struct ping expected = packet(t->generation,draw,1,phase+1);
    if (memcmp(&request,&expected,sizeof request)) return 0;
    const unsigned op = dependency_pick(slots,phase,draw);
    const unsigned target = pool_block(slots,op,2);
    if (!op || target >= 2*slots || pool_version(slots,op,2) != phase+1) return 0;
    unsigned slot = slots;
    for (unsigned i=0; i<slots; ++i) {
        if (directory[i] == target) {
            if (owner || slot != slots) return 0;
            slot = i;
        }
    }
    const unsigned char *digest = phase ? table[target].updated : table[target].original;
    unsigned char reply[32] = {0};
    if (!owner && (slot == slots || !binary_digest(d,stable[slot],reply))) return 0;
    const uint64_t before = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (!hold_signal(t,d,op,2,2097152) || !hold_control(t,d,2,reply,sizeof reply) ||
        memcmp(digest,reply,sizeof reply)) return 0;
    struct pollfd pending = {t->f.dr,POLLIN,0};
    if (owner && poll(&pending,1,0) != 0) return 0;
    const uint64_t held = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (held != before) return 0;
    const unsigned state = dependency_next(slots,1,op,op,held-before,1);
    const struct pool_key key = {t->generation,11,4,7,1,op,2,slots};
    if (state != 2 || !hold_signal(t,d,op,1,2) ||
        !pool_move(t,d,owner ? scratch : stable[slot],key,digest)) return 0;
    const uint64_t after = owner ? t->meter->received[1] : t->meter->bytes[1];
    if (after < before || dependency_next(slots,state,op,op,after-before,1) != 3 ||
        dependency_next(slots,3,op,op,after-before,1) || !hold_signal(t,d,op,1,3) ||
        (owner && !wipe_slot(scratch)) || !hold_signal(t,d,op,2,4)) return 0;
    return printf("dependency %u %u %u %u 0 2097152 1\n",phase,op,target,phase+1) > 0;
}

static int full_run(struct swap_trial *t, unsigned char *base, struct deadline limit)
{
    const unsigned slots = plan.slots;
    if ((slots != 384 && slots != 1536) || (slots == 1536 && plan.dependency && plan.credit != 2)) return 0;
    const int owner = t->role == 1;
    struct sparse_digest table[3072];
    unsigned char *stable[1536], *scratch = base+(size_t)slots*2097152;
    unsigned directory[1536], cursor = 1, audit = 1;
    if ((plan.loss || plan.withdraw) && (slots != 1536 || plan.credit != 2 || plan.dependency ||
        pool_fits(2*slots,1) || !pool_fits(2*slots,0) ||
        printf("rejected lossless 3072 before-fill\n") < 0 || fflush(stdout))) return 0;
    t->meter->spaced = slots == 384;
    for (unsigned i=0; i<slots; ++i) {
        stable[i] = base+i*2097152u;
        directory[i] = owner ? i : UINT32_MAX;
        if (!sparse_generate(slots,t,limit,stable[i],&table[i],i)) return 0;
    }
    for (unsigned phase=0; phase<=2; ++phase) {
        if (phase && owner) {
            for (unsigned i=0; i<slots; ++i) {
                const unsigned x = full_slot(slots,1,phase,i);
                if (x >= slots || directory[x] >= 2*slots) return 0;
                const unsigned id = directory[x];
                if (!(phase == 1 ? sparse_update(limit,stable[x],&table[id]) :
                      sparse_check(limit,stable[x],table[id].updated)) ||
                    !full_read(&cursor,phase,i,0,id,UINT32_MAX)) return 0;
            }
        }
        if (!full_barrier(t,limit,2*phase+1)) return 0;
        for (unsigned i=0; i<slots; ++i) {
            const uint64_t sent = t->meter->bytes[1], received = t->meter->received[1];
            const unsigned op = slots*phase+i+1, x = full_slot(slots,t->role,phase,i);
            const unsigned a = pool_block(slots,op,1), b = phase ? pool_block(slots,op,2) : 0;
            uint64_t start,blocked = 0;
            if (x >= slots || a >= 2*slots || b >= 2*slots || !sample_ms(&start)) return 0;
            const uint32_t left = remaining(limit.start,start,limit.budget);
            const uint32_t stall = phase ? plan.swap : plan.fill;
            const struct deadline d = {start,left < stall ? left : stall};
            if (!d.budget || !confirm_ticket(t,d,full_ticket(slots,op,2),CF_REQUEST_RESERVED,CF_RECEIVING))
                return trial_abort(t->meter,d,op,1);
            if (!phase) {
                const struct pool_key key = {t->generation,11,3,7,1,op,1,slots};
                if (!sparse_generate(slots,t,d,scratch,&table[a],a)) return trial_abort(t->meter,d,op,2);
                if (!pool_move(t,d,owner ? scratch : stable[x],key,table[a].original)) return trial_abort(t->meter,d,op,3);
            } else {
                const unsigned char *va = table[a].updated;
                const unsigned char *vb = phase == 1 ? table[b].original : table[b].updated;
                if (directory[x] != (owner ? a : b) ||
                    !exchange_pool(slots,t,d,op,stable[x],scratch,owner ? va : vb,owner ? vb : va,&blocked))
                    return trial_abort(t->meter,d,op,3);
            }
            if (!confirm_ticket(t,d,full_ticket(slots,op,3),CF_VERIFIED,CF_PREPARED) ||
                !hold_signal(t,d,op,1,CF_PROMISE) || !hold_signal(t,d,op,2,CF_PROMISED) ||
                !confirm_ticket(t,d,full_ticket(slots,op,4),CF_COMMITTED,CF_SETTLING)) return trial_abort(t->meter,d,op,4);
            if (!owner && !hold_signal(t,d,op,1,CF_PUBLISH)) return trial_abort(t->meter,d,op,5);
            if (phase) {
                unsigned char *old = stable[x];
                stable[x] = scratch;
                scratch = old;
                directory[x] = owner ? b : a;
            } else if (!owner) directory[x] = a;
            if (owner && !hold_signal(t,d,op,1,CF_PUBLISH)) return trial_abort(t->meter,d,op,5);
            if (!wipe_slot(scratch) || !hold_signal(t,d,op,2,CF_PAIR_SETTLED) ||
                !confirm_ticket(t,d,full_ticket(slots,op,5),CF_SETTLED,CF_IDLE)) return trial_abort(t->meter,d,op,6);
            if (phase && owner &&
                (!(phase == 1 ? sparse_update(d,stable[x],&table[b]) :
                   sparse_check(d,stable[x],table[b].updated)) ||
                 !full_read(&cursor,phase,i,1,directory[x],a))) return trial_abort(t->meter,d,op,7);
            if (sent > t->meter->bytes[1] || received > t->meter->received[1])
                return trial_abort(t->meter,d,op,8);
            const uint64_t tx = t->meter->bytes[1]-sent, rx = t->meter->received[1]-received;
            audit = transfer_step(slots,t->role,audit,op,tx,rx);
            if (!audit || !wait_ms(d) || printf("transfer %u %u %u %" PRIu64 " %" PRIu64 "\n",
                    op,a,b,tx,rx) < 0) return trial_abort(t->meter,d,op,8);
            if (!(op%32) && (!scan_pool(slots,base,op) || printf("group %u %u\n",op,cursor) < 0 || fflush(stdout))) return 0;
        }
        for (unsigned i=0; i<slots; ++i) {
            const unsigned x = full_slot(slots,t->role,phase,i), op = phase*slots+i+1;
            const unsigned id = !phase && owner ? i : pool_block(slots,op,owner ? 2u : 1u);
            if (x >= slots || id >= 2*slots || directory[x] != id ||
                !sparse_check(limit,stable[x],phase ? table[id].updated : table[id].original))
                return 0;
        }
        if (!full_barrier(t,limit,2*phase+2)) return 0;
        if (plan.withdraw == phase+1) {
            if (audit != slots*plan.withdraw+1 || cursor != (owner && phase ? 3073u : 1u)) return 0;
            for (unsigned i=0; i<slots; ++i)
                if (withdraw_version(plan.withdraw,audit,directory[i]) !=
                    (t->role == plan.withdraw ? plan.withdraw : 0u)) return 0;
            if (t->role == plan.withdraw) {
                if (owner) {
                    if (directory[0] || !sparse_check(limit,stable[0],table[0].original)) return 0;
                    for (unsigned j=0; j<1048576; ++j) stable[0][j] ^= 255u;
                    unsigned char partial_digest[32];
                    if (!binary_digest(limit,stable[0],partial_digest) ||
                        !memcmp(partial_digest,table[0].original,32) ||
                        !memcmp(partial_digest,table[0].updated,32)) return 0;
                }
                if (!stop_local()) return 0;
            }
            explicit_bzero(table,sizeof table);
            return 1;
        }
        if (plan.loss) break;
        if (plan.dependency) {
            if (!dependency_read(t,limit,phase,stable,scratch,directory,table)) return 0;
            if (phase == 1) break;
        }
    }
    explicit_bzero(table,sizeof table);
    const struct meter *m = t->meter;
    if (plan.loss) {
        if (audit != 1537 || cursor != 1 ||
            m->bytes[0] != (owner ? 347360u : 150752u) ||
            m->received[0] != (owner ? 150752u : 347360u) ||
            m->bytes[1] != (owner ? 3230665904u : 3248u) ||
            m->received[1] != (owner ? 3248u : 3230665904u)) return 0;
        if (!owner) return 1;
        struct ping notice;
        const struct ping expected = packet(t->generation,audit,2,11);
        if (!io(limit,t->meter,0,t->f.cr,&notice,sizeof notice,0) ||
            memcmp(&notice,&expected,sizeof notice)) return 0;
        const unsigned reply = cf_decode32(notice.generation);
        for (unsigned i=0; i<slots; ++i) {
            const unsigned id = pool_block(slots,i+1,1);
            if (id != slots+i || lost_version(t->generation,reply,audit,id) != pool_version(slots,i+1,1) ||
                lost_version(t->generation,reply,audit,directory[i])) return 0;
        }
        return printf("lost V %u %u 1 %zu terminal\n",slots,2*slots,(size_t)slots*2097152) > 0;
    }
    if (plan.dependency && slots == 1536)
        return audit == 3073 && cursor == (owner ? 3073u : 1u) &&
            m->bytes[0]+16 == (owner ? 495088u : 298384u) &&
            m->received[0]+16 == (owner ? 298384u : 495088u) &&
            m->bytes[1] == (owner ? 6461328560ULL : 3234872496ULL) &&
            m->received[1] == (owner ? 3234872496ULL : 6461328560ULL);
    if (plan.dependency)
        return audit == 769 && cursor == (owner ? 769u : 1u) &&
            m->bytes[0]+16 == (owner ? 101744u : 28048u) &&
            m->received[0]+16 == (owner ? 28048u : 101744u) &&
            m->bytes[1] == (owner ? 1615334576u : 811875504u) &&
            m->received[1] == (owner ? 811875504u : 1615334576u);
    if (slots == 1536) {
        const unsigned a = m->credit == 2 ? 642352u : m->credit ? 838960u : 445744u;
        const unsigned b = m->credit == 2 ? 445744u : m->credit ? 740656u : 150832u;
        return audit == 4609 && cursor == (owner ? 6145u : 1u) &&
            m->bytes[0]+16 == (owner ? a : b) &&
            m->received[0]+16 == (owner ? b : a) &&
            m->bytes[1] == (owner ? 9691991216ULL : 6461328560ULL) &&
            m->received[1] == (owner ? 6461328560ULL : 9691991216ULL);
    }
    return audit == 1153 && cursor == (owner ? 1537u : 1u) &&
        m->bytes[0]+16 == (owner ? 113968u : 40240u) &&
        m->received[0]+16 == (owner ? 40240u : 113968u) &&
        m->bytes[1] == (owner ? 2423000240u : 1615334576u) &&
        m->received[1] == (owner ? 1615334576u : 2423000240u);
}

static int pool_snapshot(unsigned k, uintptr_t base, unsigned generation, int removed)
{
    struct cf_mapping m = {.mode=k,.pid=(uint64_t)getpid(),.epoch=generation,
        .base=base,.need=k*822083584ULL,.flags=3};
    if (inspect_mapping(&m,removed,generation)) return 0;
    if (removed) return locked_bytes() == 0;
    return locked_bytes() == m.need && (k == 1 ? cf_check_mapping(&m) == 2 : capacity_mapping(k,m)) &&
           printf("mapping %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                  m.size,m.rss,m.locked,m.swap) > 0;
}

static unsigned copy_view(unsigned char *view, const unsigned char *slot, unsigned stage,
                          unsigned directory, unsigned verified)
{
    const unsigned count = replica_view_bytes(stage,directory,1,verified);
    if (count) memcpy(view,slot,count);
    return count;
}

static int integrity_run(struct swap_trial *t, unsigned char *base, struct deadline d)
{
    const int owner = t->role == 1;
    unsigned char *candidate = base, *backup = base+2097152, *fresh = base+4194304;
    unsigned char *view = base+6291456;
    unsigned repairs = 0;
    for (unsigned i=0; i<80; ++i) {
        const unsigned phase = i/20, fault = i/4%5, source = i%4, op = 1537+i;
        struct sparse_digest digest;
        struct pool_key key = {t->generation,11,3,7,1,op,1,1536};
        if (pool_block(1536,op,1) != i || pool_version(1536,op,1) != 2 ||
            !sparse_generate(1536,t,d,candidate,&digest,i)) return 0;
        if (owner) {
            if (!sparse_update(d,candidate,&digest)) return 0;
            if (source != 1) memcpy(backup,candidate,2097152);
            if (source == 3) backup[4096] ^= 1;
        }
        if (phase && !pool_move(t,d,candidate,key,digest.updated)) return 0;
        const int inject = owner == (phase == 0);
        unsigned stage = 0, rejected = 0, delivered = 0;
        uint64_t start = 0, end = 0;
        unsigned id = i, length = 2097152, version = 2;
        unsigned char hash[32];
        if (inject) {
            if (!sparse_check(d,candidate,digest.updated)) return 0;
            if (phase >= 2 && !hold_signal(t,d,op,2,phase == 2 ? 20u : 21u)) return 0;
            while (stage < phase) {
                if (replica_view_bytes(stage,1,1,1) || !sparse_check(d,candidate,digest.updated))
                    return 0;
                stage = cf_replica_stage(stage,1);
            }
            if (phase == 3 && (!scan_pool(1536,base,op) || !sample_ns(&start))) return 0;
            switch (fault) {
                case 0: candidate[1048576] ^= 1; break;
                case 1: memcpy(candidate+4096,candidate+8192,4096); break;
                case 2:
                    for (unsigned j=0; j<2097152; ++j) candidate[j] ^= 255u;
                    version = 1;
                    if (!sparse_check(d,candidate,digest.original)) return 0;
                    break;
                case 3: id ^= 1; break;
                default:
                    memmove(candidate+1048576,candidate+1052672,1044480);
                    length -= 4096;
                    break;
            }
            if (phase == 3) {
                const struct timespec delay = {0,100000000};
                if (nanosleep(&delay,NULL) || !sample_ns(&end) || !scrub_due(start,end)) return 0;
            }
            if (!binary_digest(d,candidate,hash)) return 0;
            const unsigned valid = integrity_action(id == i,length,version,
                !memcmp(hash,digest.updated,32),0,0,0) == CF_DELIVER;
            rejected = copy_view(view,candidate,stage,id == i,valid);
            stage = cf_replica_stage(stage,valid);
            if (stage != 5 || rejected || copy_view(view,candidate,stage,1,1)) return 0;
        } else if (phase >= 2 && !hold_signal(t,d,op,2,phase == 2 ? 20u : 21u)) return 0;

        /* The side that inspected the bytes emits the directory verdict.
         * Both observers independently check it against the planned fault. */
        const unsigned detector = phase ? 2u : 1u;
        struct ping notice = packet(t->generation,op,detector,id == i ? 22u : 23u);
        const struct ping required = packet(t->generation,op,detector,fault == 3 ? 23u : 22u);
        if (!hold_control(t,d,detector,&notice,sizeof notice) ||
            memcmp(&notice,&required,sizeof notice)) return 0;
        const unsigned trusted = cf_decode32(notice.lane) == 22;
        const unsigned retry = source == 0 && fault != 3;
        if (owner) {
            const unsigned allowed = source != 2, copy = source == 1 ? 0u : 2u;
            unsigned checked = 0;
            if (allowed && copy && trusted) {
                if (!binary_digest(d,backup,hash)) return 0;
                checked = !memcmp(hash,digest.updated,32);
            }
            if (integrity_action(trusted,0,0,0,copy,allowed,checked) != 2*retry) return 0;
        }
        if (!hold_signal(t,d,op,1,24+retry)) return 0;
        if (retry) {
            key.attempt = 4;
            unsigned char *p = owner ? backup : fresh;
            if (!pool_move(t,d,p,key,digest.updated) || !binary_digest(d,p,hash) ||
                integrity_action(1,2097152,2,!memcmp(hash,digest.updated,32),0,0,0) != 1) return 0;
            if (!owner) {
                unsigned incoming = 0;
                while (incoming < 3) {
                    if (!sparse_check(d,fresh,digest.updated)) return 0;
                    incoming = cf_replica_stage(incoming,1);
                }
                if (!binary_digest(d,fresh,hash)) return 0;
                delivered = copy_view(view,fresh,incoming,trusted,!memcmp(hash,digest.updated,32));
                if (delivered != 2097152 || !sparse_check(d,view,digest.updated) ||
                    copy_view(view,fresh,cf_replica_stage(incoming,1),1,1)) return 0;
            }
            ++repairs;
        }
        if (!wipe_slot(view) || printf("view %u %u %u %u %llu\n",op,stage,rejected,delivered,
            (unsigned long long)(end-start)) < 0) return 0;
        if (!wipe_slot(candidate) || !wipe_slot(backup) || !wipe_slot(fresh) ||
            printf("quarantine %u %u %u %u 2097152 %u %u cleared\n",op,phase,fault,source,rejected,retry) < 0)
            return 0;
    }
    const struct meter *m = t->meter;
    return repairs == 16 && m->bytes[0]+16 == (owner ? 12560u : 9744u) &&
        m->received[0]+16 == (owner ? 9744u : 12560u) &&
        m->bytes[1] == (owner ? 159853744u : 3248u) &&
        m->received[1] == (owner ? 3248u : 159853744u);
}

#include "page_transport.h"

struct touch_job {
    volatile unsigned char *p;
    uint64_t start, end;
    unsigned char value;
    int ok;
};

static void *sample_touch(void *arg)
{
    struct touch_job *job = arg;
    if (!sample_ns(&job->start)) return NULL;
    for (unsigned i=0; i<4096; ++i) job->p[i*4096] = job->value;
    if (!sample_ns(&job->end) || job->end < job->start) return NULL;
    for (unsigned i=0; i<4096; ++i) if (job->p[i*4096] != job->value) return NULL;
    job->ok = 1;
    return NULL;
}

static int finish_touch(struct touch_job *job, pthread_t thread, uint64_t *sorted, unsigned n)
{
    if (pthread_join(thread,NULL)) _exit(3);
    if (!job->ok || n > 100) return 0;
    if (n) {
        const uint64_t dt = job->end-job->start;
        unsigned k = n-1;
        while (k && sorted[k-1] > dt) {
            sorted[k] = sorted[k-1];
            --k;
        }
        sorted[k] = dt;
    }
    return 1;
}

static int latency_run(struct swap_trial *t, unsigned char *base, struct deadline d)
{
    const unsigned who = plan.latency;
    const int tx = t->role != who;
    const int fd = tx ? t->f.dw : t->f.dr;
    uint64_t idle[100], busy[100];
    for (unsigned n=0; n<=100; ++n) {
        struct touch_job solo = {base+2097152,0,0,(unsigned char)(2*n),0};
        struct touch_job loaded = {base+2097152,0,0,(unsigned char)(2*n+1),0};
        pthread_t thread;
        const unsigned char pattern = (unsigned char)(n+27);
        if (tx) memset(base,pattern,2097152);
        if (!tx && (pthread_create(&thread,NULL,sample_touch,&solo) ||
            !finish_touch(&solo,thread,idle,n))) return 0;
        if (!hold_signal(t,d,n+1,who,42) || !channels_open(t->f) ||
            !io(d,t->meter,1,fd,base,4096,tx)) return 0;
        uint64_t first = 0, last = 0;
        if (!tx && (!sample_ns(&first) || pthread_create(&thread,NULL,sample_touch,&loaded))) return 0;
        const int moved = io(d,t->meter,1,fd,base+4096,2093056,tx);
        if (!tx) {
            const int stamped = sample_ns(&last);
            if (!finish_touch(&loaded,thread,busy,n) || !stamped || !moved ||
                first > loaded.start || loaded.end > last) return 0;
            for (unsigned i=0; i<2097152; ++i) if (base[i] != pattern) return 0;
            if (n && printf("latency %u %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
                n,solo.end-solo.start,loaded.end-loaded.start,last-first) < 0) return 0;
        }
        if (!moved || !hold_signal(t,d,n+1,3-who,43)) return 0;
    }
    const struct meter *m = t->meter;
    if (m->bytes[0]+16 != 4896 || m->received[0]+16 != 4896 ||
        m->bytes[1] != (tx ? 211815600u : 3248u) ||
        m->received[1] != (tx ? 3248u : 211815600u)) return 0;
    return tx || printf("touch %u %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 " %u\n",
        who,idle[94],busy[94],idle[99],busy[99],local_threshold(idle[94],busy[94])) > 0;
}

static int locked_trial(struct streams f, struct meter *m, unsigned role, unsigned generation,
                        int command, int reply, unsigned slots, unsigned n)
{
    if ((slots != 384 && slots != 1536) || (n != 8 && n != 96 && n != slots && (n || slots != 384)))
        return 0;
    if (n == slots && (plan.slots != slots || !plan.work)) return 0;
    const unsigned k = slots/384;
    const size_t len = k*822083584ULL;
    struct rlimit lim;
    if (sysconf(_SC_PAGESIZE) != 4096 || getrlimit(RLIMIT_MEMLOCK,&lim) ||
        lim.rlim_cur != len || lim.rlim_max != len || locked_bytes()) return 0;
    unsigned char *p = mmap(NULL,len,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    if (p == MAP_FAILED) return 0;
    const uintptr_t base = (uintptr_t)p;
    int touched = !madvise(p,len,MADV_DONTDUMP) && !madvise(p,len,MADV_NOHUGEPAGE) &&
        !madvise(p,len,MADV_DONTFORK);
    for (size_t i=0; touched && i<k; ++i)
        touched = cf_touch(p+i*822083584,200704,90) == 200704;
    const int pinned = touched && !mlock(p,len);
    struct deadline limit = {0,n == 96 ? 1740000u : 240000u};
    struct swap_trial t = {f,m,generation,role,0,0,{NULL,NULL},command,reply};
    unsigned char *scratch = NULL;
    int ok = pinned && sample_ms(&limit.start) && pool_snapshot(k,base,generation,0);
    if (n == slots) limit = (struct deadline){m->start,plan.work};
    for (unsigned i=0; ok && !n && i<3; ++i) {
        const unsigned slot = locked_slot(role,i);
        if (slot >= 392) { ok = 0; break; }
        unsigned char *const address = p+slot*2097152u;
        if (i == 2) scratch = address;
        else t.slots[i] = address;
    }
    ok = ok && scan_pool(slots,p,0) && hold_signal(&t,limit,1,1,7) && hold_signal(&t,limit,1,2,7) &&
         (plan.latency ? (slots == 1536 && n == 96 && latency_run(&t,p,limit)) :
          plan.pages ? (slots == 1536 && n == 96 && page_transport(&t,p,limit,plan.pages%5)) :
          plan.integrity ? (slots == 1536 && n == 96 && integrity_run(&t,p,limit)) :
          n == slots ? full_run(&t,p,limit) : n ? calibration_run(slots,&t,p,n,limit) : sparse_run(&t,&scratch,16)) &&
         pool_snapshot(k,base,generation,0) &&
         (plan.loss || plan.withdraw || (hold_signal(&t,limit,769,1,8) && hold_signal(&t,limit,769,2,8)));
    if (pinned) {
        explicit_bzero(p,len);
        for (size_t i=0; i<len; ++i) if (((volatile unsigned char *)p)[i]) ok = 0;
        if (ok && !scan_pool(slots,p,UINT32_MAX)) ok = 0;
        if (plan.withdraw == role && !stamp(&timing.erased)) ok = 0;
        if (munlock(p,len)) ok = 0;
        if (plan.withdraw == role && (!stamp(&timing.unlocked) || locked_bytes())) ok = 0;
    }
    if (munmap(p,len) || !pool_snapshot(k,base,generation,1)) return 0;
    if (plan.withdraw) {
        const unsigned who = plan.withdraw;
        if (!ok) return 0;
        if (role == who) {
            unsigned char ack;
            if (!stamp(&timing.removed) ||
                write(local_fd,&timing,sizeof timing) != (ssize_t)sizeof timing ||
                read(local_fd,&ack,1) != 1 || ack != 1) return 0;
        }
        if (!hold_signal(&t,limit,who,who,12) || !hold_signal(&t,limit,who,3-who,13)) return 0;
        const unsigned ac = who == 1 ? 347376u : 494864u;
        const unsigned bc = who == 1 ? 150768u : 298256u;
        const uint64_t ad = who == 1 ? 3230665904ULL : 6461328560ULL;
        const uint64_t bd = who == 1 ? 3248u : 3230665904ULL;
        if (m->bytes[0] != (role == 1 ? ac : bc) || m->received[0] != (role == 1 ? bc : ac) ||
            m->bytes[1] != (role == 1 ? ad : bd) || m->received[1] != (role == 1 ? bd : ad)) return 0;
        return printf("lost U 0 1536 %u 3221225472 terminal\nlocked %u %zu 0\n",
                      who,slots*who,len) > 0;
    }
    return ok && printf("locked %u %zu 0\n",plan.latency ? 101u : plan.pages ? 10240u : plan.integrity ? 80u : plan.loss ? slots : n == slots ? (plan.dependency ? 2*slots : 3*slots) : n ? 2*n : 5u,len) > 0;
}
#endif
