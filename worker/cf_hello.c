// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_hello.h"
/*@ assigns \nothing;
    behavior allow:
      assumes (0 < v.kind && v.kind <= 2 && 0 < v.lane && v.lane <= 2 && 0 < v.here && v.here <= 2 && 0 < v.peer && v.peer <= 2 && v.here != v.peer && v.job != 0 && v.attempt != 0 && v.boot != 0 && v.remote != 0 && v.binding != 0 && v.policy != 0 && v.version == 1 && v.features == 7 && v.rx_kind == v.kind && v.rx_lane == v.lane && v.sender == v.peer && v.receiver == v.here && v.rx_job == v.job && v.rx_attempt == v.attempt && v.sender_boot == v.remote && v.receiver_boot == v.boot && v.rx_binding == v.binding && v.rx_policy == v.policy);
      ensures \result == 1;
    behavior deny:
      assumes !(0 < v.kind && v.kind <= 2 && 0 < v.lane && v.lane <= 2 && 0 < v.here && v.here <= 2 && 0 < v.peer && v.peer <= 2 && v.here != v.peer && v.job != 0 && v.attempt != 0 && v.boot != 0 && v.remote != 0 && v.binding != 0 && v.policy != 0 && v.version == 1 && v.features == 7 && v.rx_kind == v.kind && v.rx_lane == v.lane && v.sender == v.peer && v.receiver == v.here && v.rx_job == v.job && v.rx_attempt == v.attempt && v.sender_boot == v.remote && v.receiver_boot == v.boot && v.rx_binding == v.binding && v.rx_policy == v.policy);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_hello_ready(const struct cf_hello v)
{
    if (v.kind == 0 || v.kind > 2 || v.lane == 0 || v.lane > 2 ||
        v.here == 0 || v.here > 2 || v.peer == 0 || v.peer > 2 || v.here == v.peer ||
        v.job == 0 || v.attempt == 0 || v.boot == 0 || v.remote == 0 ||
        v.binding == 0 || v.policy == 0 || v.version != 1 || v.features != 7 ||
        v.rx_kind != v.kind || v.rx_lane != v.lane ||
        v.sender != v.peer || v.receiver != v.here ||
        v.rx_job != v.job || v.rx_attempt != v.attempt ||
        v.sender_boot != v.remote || v.receiver_boot != v.boot ||
        v.rx_binding != v.binding || v.rx_policy != v.policy) {
        return 0;
    }
    return 1;
}
