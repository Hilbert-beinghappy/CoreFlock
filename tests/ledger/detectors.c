/* Deliberately broken, separately compiled controls. Never link into replay. */
#if defined(TEST_RANGE)
#include "cf_range.h"
#elif defined(TEST_BYTES)
#include "cf_bytes.h"
#elif defined(TEST_CELL)
#include "cf_cell.h"
#elif defined(TEST_USE)
#include "cf_use.h"
#elif defined(TEST_LEASE)
#include "cf_lease.h"
#else
#include "cf_slot.h"
#endif

#include <limits.h>
#include <stdlib.h>

#if defined(BAD_ABI) && defined(TEST_RANGE)
_Static_assert(sizeof(struct cf_span) == 15, "intentional range ABI mismatch");
#elif defined(BAD_ABI) && defined(TEST_BYTES)
_Static_assert(sizeof(struct cf_payload) == 3, "intentional bytes ABI mismatch");
#elif defined(BAD_ABI) && defined(TEST_CELL)
_Static_assert(sizeof(struct cf_cell) == 23, "intentional cell ABI mismatch");
#elif defined(BAD_ABI) && defined(TEST_USE)
_Static_assert(sizeof(struct cf_evidence) == 31, "intentional use ABI mismatch");
#elif defined(BAD_ABI) && defined(TEST_LEASE)
_Static_assert(sizeof(struct cf_lease) == 23, "intentional lease ABI mismatch");
#elif defined(BAD_ABI)
_Static_assert(sizeof(struct cf_slot) == 15, "intentional slot ABI mismatch");
#elif defined(BAD_THREAD)
#include <pthread.h>
static volatile int shared;
static void *write_shared(void *arg)
{
    shared = 1;
    return arg;
}
#endif

int main(void)
{
#if defined(BAD_ADDRESS)
    unsigned char *base = malloc(1);
    if (!base) return 2;
    volatile unsigned char *probe = base;
    volatile size_t offset = 1;
    probe[offset] = 1;
    free(base);
#elif defined(BAD_UNDEFINED)
    volatile int value = INT_MAX;
    ++value;
#elif defined(BAD_LEAK)
    volatile uint32_t *orphan = malloc(sizeof *orphan);
    if (!orphan) return 2;
    *orphan = 1;
#elif defined(BAD_THREAD)
    pthread_t writer;
    if (pthread_create(&writer, NULL, write_shared, NULL) != 0) return 2;
    shared = 2;
    if (pthread_join(writer, NULL) != 0) return 2;
#elif !defined(BAD_ABI)
#error "select one negative control"
#endif
    return 0;
}
