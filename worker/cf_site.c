// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_site.h"
/*@ assigns \nothing;
    behavior allow:
      assumes a.host != 0 && a.root != 0 && a.engine != 0 && a.worker != 0 && a.epoch != 0 && a.seen_host == a.host && a.seen_root == a.root && a.seen_engine == a.engine && a.seen_worker == a.worker && a.seen_epoch == a.epoch && a.live == 1 && a.trusted == 1 && b.host != 0 && b.root != 0 && b.engine != 0 && b.worker != 0 && b.epoch != 0 && b.seen_host == b.host && b.seen_root == b.root && b.seen_engine == b.engine && b.seen_worker == b.worker && b.seen_epoch == b.epoch && b.live == 1 && b.trusted == 1 && a.host != b.host && a.root != b.root && a.engine != b.engine && a.worker != b.worker;
      ensures \result == 1;
    behavior deny:
      assumes !(a.host != 0 && a.root != 0 && a.engine != 0 && a.worker != 0 && a.epoch != 0 && a.seen_host == a.host && a.seen_root == a.root && a.seen_engine == a.engine && a.seen_worker == a.worker && a.seen_epoch == a.epoch && a.live == 1 && a.trusted == 1 && b.host != 0 && b.root != 0 && b.engine != 0 && b.worker != 0 && b.epoch != 0 && b.seen_host == b.host && b.seen_root == b.root && b.seen_engine == b.engine && b.seen_worker == b.worker && b.seen_epoch == b.epoch && b.live == 1 && b.trusted == 1 && a.host != b.host && a.root != b.root && a.engine != b.engine && a.worker != b.worker);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_site_distinct(struct cf_site a, struct cf_site b)
{
    if (!a.host || !a.root || !a.engine || !a.worker || !a.epoch ||
        a.seen_host != a.host || a.seen_root != a.root || a.seen_engine != a.engine ||
        a.seen_worker != a.worker || a.seen_epoch != a.epoch || a.live != 1 || a.trusted != 1 ||
        !b.host || !b.root || !b.engine || !b.worker || !b.epoch ||
        b.seen_host != b.host || b.seen_root != b.root || b.seen_engine != b.engine ||
        b.seen_worker != b.worker || b.seen_epoch != b.epoch || b.live != 1 || b.trusted != 1 ||
        a.host == b.host || a.root == b.root || a.engine == b.engine || a.worker == b.worker)
        return 0;
    return 1;
}
