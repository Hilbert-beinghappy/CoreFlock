// SPDX-License-Identifier: AGPL-3.0-only
#include "cf_admission.h"
/*@ assigns \nothing;
    behavior allow:
      assumes (v.actor == 1 || v.actor == 2) && v.session != 0 && v.claimed == v.session && v.now < v.expiry && v.policy != 0 && v.revision == v.policy && v.approved != 0 && v.image == v.approved && v.changes == 0 && v.origin != 0 && v.target != 0 && v.input <= 1 && v.ancestors <= 1 && v.output <= 1 && (v.origin == v.target || (v.input == 1 && v.ancestors == 1)) && v.output <= v.input && v.output <= v.ancestors && v.bytes > 0 && v.used + v.bytes <= v.ceiling && v.live == 1 && v.authorized == 1;
      ensures \result == 1;
    behavior deny:
      assumes !((v.actor == 1 || v.actor == 2) && v.session != 0 && v.claimed == v.session && v.now < v.expiry && v.policy != 0 && v.revision == v.policy && v.approved != 0 && v.image == v.approved && v.changes == 0 && v.origin != 0 && v.target != 0 && v.input <= 1 && v.ancestors <= 1 && v.output <= 1 && (v.origin == v.target || (v.input == 1 && v.ancestors == 1)) && v.output <= v.input && v.output <= v.ancestors && v.bytes > 0 && v.used + v.bytes <= v.ceiling && v.live == 1 && v.authorized == 1);
      ensures \result == 0;
    complete behaviors;
    disjoint behaviors;
*/
uint32_t cf_admit(struct cf_admission v)
{
    if ((v.actor != 1 && v.actor != 2) || !v.session || v.claimed != v.session ||
        v.now >= v.expiry || !v.policy || v.revision != v.policy || !v.approved ||
        v.image != v.approved || v.changes != 0 || !v.origin || !v.target ||
        v.input > 1 || v.ancestors > 1 || v.output > 1 ||
        (v.origin != v.target && (!v.input || !v.ancestors)) ||
        v.output > v.input || v.output > v.ancestors || !v.bytes ||
        v.used > v.ceiling || v.bytes > v.ceiling-v.used ||
        v.live != 1 || v.authorized != 1)
        return 0;
    return 1;
}
