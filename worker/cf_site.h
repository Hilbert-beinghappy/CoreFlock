// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_SITE_H
#define CF_SITE_H
#include <stdint.h>

/* Each reference is issued by the same trusted registry on both sides. */
struct cf_site {
    uint32_t host, root, engine, worker, epoch;
    uint32_t seen_host, seen_root, seen_engine, seen_worker, seen_epoch;
    uint32_t live, trusted;
};

/* One means distinct, matching and current. No resource grant is implied. */
uint32_t cf_site_distinct(struct cf_site a, struct cf_site b);
#endif
