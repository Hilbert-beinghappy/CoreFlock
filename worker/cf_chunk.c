// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_chunk.h"
/*@ assigns \nothing;
    behavior allow:
      assumes (v.binding != 0 && v.job != 0 && v.attempt != 0 && v.policy != 0 && v.operation != 0 && v.object != 0 && v.version != 0 && v.slot != 0 && v.live == 1 && v.rx_binding == v.binding && v.rx_job == v.job && v.rx_attempt == v.attempt && v.rx_policy == v.policy && v.rx_operation == v.operation && v.rx_object == v.object && v.rx_version == v.version && v.rx_slot == v.slot && v.rx_block == v.block && v.rx_total == v.total && v.offset == v.cursor && v.total <= 2097152 && v.cursor < v.total && v.count != 0 && v.count <= 16384 && v.count <= v.total - v.cursor);
      ensures \result == v.cursor + v.count;
    behavior deny:
      assumes !(v.binding != 0 && v.job != 0 && v.attempt != 0 && v.policy != 0 && v.operation != 0 && v.object != 0 && v.version != 0 && v.slot != 0 && v.live == 1 && v.rx_binding == v.binding && v.rx_job == v.job && v.rx_attempt == v.attempt && v.rx_policy == v.policy && v.rx_operation == v.operation && v.rx_object == v.object && v.rx_version == v.version && v.rx_slot == v.slot && v.rx_block == v.block && v.rx_total == v.total && v.offset == v.cursor && v.total <= 2097152 && v.cursor < v.total && v.count != 0 && v.count <= 16384 && v.count <= v.total - v.cursor);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_chunk_end(const struct cf_chunk v)
{
    if (v.live != 1 || v.binding == 0 || v.job == 0 || v.attempt == 0 ||
        v.policy == 0 || v.operation == 0 || v.object == 0 || v.version == 0 || v.slot == 0 ||
        v.rx_binding != v.binding || v.rx_job != v.job || v.rx_attempt != v.attempt ||
        v.rx_policy != v.policy || v.rx_operation != v.operation || v.rx_object != v.object ||
        v.rx_block != v.block || v.rx_version != v.version || v.rx_slot != v.slot ||
        v.rx_total != v.total || v.offset != v.cursor || v.total > 2097152u ||
        v.cursor >= v.total || v.count == 0 || v.count > 16384u || v.count > v.total - v.cursor) {
        return 0;
    }
    return v.cursor + v.count;
}
