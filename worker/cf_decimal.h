// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_DECIMAL_H
#define CF_DECIMAL_H
#include <stdint.h>

/* Initialize to {0,0}. Only state 1 can terminate a field. State 2 rejects it. */
struct cf_decimal { uint64_t value, state; };
struct cf_decimal cf_digit(struct cf_decimal d, uint64_t c);
#endif
