// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_receipt.h"
/*@ assigns \nothing;
    behavior more:
      assumes (v.ref != 0 && v.completed == v.ref && v.io == 1 && v.live == 1 && v.source == 1 && v.cursor < v.finish && v.finish <= v.total && v.total <= 2097152 && v.count <= 16384 && v.count == v.finish - v.cursor && v.finish < v.total && v.digest == 0);
      ensures \result == 1;
    behavior ready:
      assumes (v.ref != 0 && v.completed == v.ref && v.io == 1 && v.live == 1 && v.source == 1 && v.cursor < v.finish && v.finish <= v.total && v.total <= 2097152 && v.count <= 16384 && v.count == v.finish - v.cursor && v.finish == v.total && v.digest == 1);
      ensures \result == 2;
    behavior deny:
      assumes !((v.ref != 0 && v.completed == v.ref && v.io == 1 && v.live == 1 && v.source == 1 && v.cursor < v.finish && v.finish <= v.total && v.total <= 2097152 && v.count <= 16384 && v.count == v.finish - v.cursor && v.finish < v.total && v.digest == 0) || (v.ref != 0 && v.completed == v.ref && v.io == 1 && v.live == 1 && v.source == 1 && v.cursor < v.finish && v.finish <= v.total && v.total <= 2097152 && v.count <= 16384 && v.count == v.finish - v.cursor && v.finish == v.total && v.digest == 1));
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_receipt_result(const struct cf_receipt v)
{
    if (v.ref == 0 || v.completed != v.ref || v.io != 1 || v.live != 1 ||
        v.source != 1 || v.cursor >= v.finish || v.finish > v.total ||
        v.total > 2097152u || v.count > 16384u || v.count != v.finish - v.cursor) {
        return 0;
    }
    if (v.finish == v.total) {
        return v.digest == 1 ? 2u : 0u;
    }
    return v.digest == 0 ? 1u : 0u;
}
