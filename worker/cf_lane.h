// SPDX-License-Identifier: AGPL-3.0-only
#ifndef CF_LANE_H
#define CF_LANE_H
#include <stdint.h>

/* Formal M2 only. All times are ms since setup began. Lane 0 control, 1 data.
 * UINT32_MAX closes both lanes, zero waits, otherwise commit the returned
 * ready time before sending. See docs/m2-lane.md for owner obligations. */
uint32_t cf_lane(uint32_t calibrated, uint32_t end, uint32_t elapsed,
                 uint32_t cleanup, uint32_t stop, uint32_t next,
                 uint32_t lane, uint32_t bytes);
#endif
