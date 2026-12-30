// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_AUTHORITY_H
#define CF_AUTHORITY_H
#include <stdint.h>

/* Owner-only profile (0 ordinary, 1 formal M2), fresh calibration flag,
 * approved end, elapsed time, cleanup reserve (all ms), stop signal.
 * Returns remaining work time. Latch zero and begin cleanup immediately. */
uint32_t cf_authority(uint32_t p, uint32_t k, uint32_t t,
                      uint32_t e, uint32_t c, uint32_t r);
#endif
