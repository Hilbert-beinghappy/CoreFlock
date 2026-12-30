// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_PACE_H
#define CF_PACE_H
#include <stdint.h>

/* One owner, one direction, zero-initialize once per authorized round.
 * Use elapsed monotonic milliseconds, lane 0 control, 1 data. Pass nonzero
 * stop on cancellation or clock failure. 0 waits, 1 admits one immediate
 * write of at most bytes, 2 permanently closes both lanes. */
struct cf_pace { uint32_t ctrl, data; };
uint32_t cf_permit(struct cf_pace *s, uint32_t tick, uint32_t lane,
                   uint32_t bytes, uint32_t stop);
#endif
