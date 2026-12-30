// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_RECEIPT_H
#define CF_RECEIPT_H
#include <stdint.h>

struct cf_receipt {
    uint32_t ref, cursor, finish, total, completed, count, io, live, source, digest;
};

/* Locally observed evidence. 0 quarantine, 1 more bytes, 2 verified for preparation. */
uint32_t cf_receipt_result(struct cf_receipt v);
#endif
