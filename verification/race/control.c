// SPDX-License-Identifier: AGPL-3.0-only
#ifndef BAD_THREAD
#error "only build this intentional race as a negative control"
#endif
#include <stddef.h>
#include <pthread.h>
#include <stdatomic.h>
static volatile int shared[64];
static atomic_int written;

/* A relaxed flag separates the writes in real time without a
 * synchronizes-with edge. Only the negative control races. */
static void *write_shared(void *arg)
{
    for (unsigned i = 0; i < 64; ++i) shared[63u - i] = 1;
    atomic_store_explicit(&written, 1, memory_order_relaxed);
    return arg;
}

int main(void)
{
    pthread_t writer;
    if (pthread_create(&writer, NULL, write_shared, NULL) != 0) return 2;
    while (!atomic_load_explicit(&written, memory_order_relaxed)) { }
    for (unsigned i = 0; i < 64; ++i) shared[i] = 2;
    if (pthread_join(writer, NULL) != 0) return 2;
    return 0;
}
