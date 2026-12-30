# Exchange decision replay

One serialized owner retains the generation, decision number and current phase for one prepared exchange. The generation binds both boot identities and the session. Neither identifier may be zero or reused. Only the trusted owner may supply the retained values. The last four inputs are observed generation, observed decision, retained phase and requested event.

Phases 1 through 4 mean prepared, promised by the provider, published by the owner and settled. Events 1 through 3 request those transitions in order. Event 4 queries the retained phase. A duplicate preserves the phase. Only a strict increase permits a corresponding one-time effect. The owner must serialize the effect and its phase change, retain the final record through drainage and freeze the operation on uncertainty. A zero result freezes the exchange. Never reset it on a reconnect.

Validate authorization, content and both peer identities separately before invoking this decision. It supplies no storage or recovery across restarts.
