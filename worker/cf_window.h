// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_WINDOW_H
#define CF_WINDOW_H
#include <stdint.h>

/* N, worst 32-object fill, worst 32-pair exchange, local work including cleanup,
 * remaining authorization. Times are in ms. Zero means no admissible window. */
uint32_t cf_window(uint32_t n, uint32_t f, uint32_t x, uint32_t l, uint32_t t);
#endif
