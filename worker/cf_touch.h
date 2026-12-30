// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_TOUCH_H
#define CF_TOUCH_H
#include <stdint.h>

/* For a valid request, p owns pages * 4096 writable, initialized bytes.
 * Returns the number of touched pages, or zero on refusal. */
uint32_t cf_touch(uint8_t *p, uint32_t pages, uint32_t tag);
#endif
