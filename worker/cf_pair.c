// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_pair.h"
/*@ assigns \nothing;
    behavior allow:
      assumes (0 < v.here && v.here <= 2 && 0 < v.peer && v.peer <= 2 && v.here != v.peer && v.job != 0 && v.attempt != 0 && v.boot != 0 && v.remote != 0 && v.generation != 0 && v.stop == 0 && v.tick < v.expiry && v.expiry <= 7200000 && v.ctrl_here == v.here && v.ctrl_peer == v.peer && v.ctrl_job == v.job && v.ctrl_attempt == v.attempt && v.ctrl_boot == v.boot && v.ctrl_remote == v.remote && v.ctrl_generation == v.generation && v.ctrl_lane == 1 && v.ctrl_ref != 0 && v.ctrl_flags == 31 && v.data_here == v.here && v.data_peer == v.peer && v.data_job == v.job && v.data_attempt == v.attempt && v.data_boot == v.boot && v.data_remote == v.remote && v.data_generation == v.generation && v.data_lane == 2 && v.data_ref != 0 && v.data_flags == 31 && v.ctrl_ref != v.data_ref);
      ensures \result == 1;
    behavior deny:
      assumes !(0 < v.here && v.here <= 2 && 0 < v.peer && v.peer <= 2 && v.here != v.peer && v.job != 0 && v.attempt != 0 && v.boot != 0 && v.remote != 0 && v.generation != 0 && v.stop == 0 && v.tick < v.expiry && v.expiry <= 7200000 && v.ctrl_here == v.here && v.ctrl_peer == v.peer && v.ctrl_job == v.job && v.ctrl_attempt == v.attempt && v.ctrl_boot == v.boot && v.ctrl_remote == v.remote && v.ctrl_generation == v.generation && v.ctrl_lane == 1 && v.ctrl_ref != 0 && v.ctrl_flags == 31 && v.data_here == v.here && v.data_peer == v.peer && v.data_job == v.job && v.data_attempt == v.attempt && v.data_boot == v.boot && v.data_remote == v.remote && v.data_generation == v.generation && v.data_lane == 2 && v.data_ref != 0 && v.data_flags == 31 && v.ctrl_ref != v.data_ref);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_pair_ready(const struct cf_pair v)
{
    if (v.here == 0 || v.here > 2 || v.peer == 0 || v.peer > 2 || v.here == v.peer ||
        v.job == 0 || v.attempt == 0 || v.boot == 0 ||
        v.remote == 0 || v.generation == 0 || v.stop != 0 ||
        v.tick >= v.expiry || v.expiry > 7200000u ||
        v.ctrl_here != v.here || v.ctrl_peer != v.peer ||
        v.ctrl_job != v.job || v.ctrl_attempt != v.attempt ||
        v.ctrl_boot != v.boot || v.ctrl_remote != v.remote ||
        v.ctrl_generation != v.generation ||
        v.data_here != v.here || v.data_peer != v.peer ||
        v.data_job != v.job || v.data_attempt != v.attempt ||
        v.data_boot != v.boot || v.data_remote != v.remote ||
        v.data_generation != v.generation ||
        v.ctrl_lane != 1 || v.data_lane != 2 ||
        v.ctrl_flags != 31 || v.data_flags != 31 ||
        v.ctrl_ref == 0 || v.data_ref == 0 || v.ctrl_ref == v.data_ref) {
        return 0;
    }
    return 1;
}
