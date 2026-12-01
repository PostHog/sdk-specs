## Context

`evaluate-flags` defines `unresolved_dependency` as "a flag the definition depends on has a loaded definition but was unresolved". The holdout membership requirement says missing required identity "SHALL follow existing inconclusive/fallback rules", and the per-condition aggregation requirement makes a group holdout without a usable key `missing_context`. Neither says whether the release conditions after the holdout contribute causes.

The flags service has no unresolved reasons: it has the stored identity, or hashes an empty identifier for a missing group key, so it always resolves the holdout. The reason is an SDK concept, and this choice only affects `unresolved_flags`.

## Decisions

1. Release conditions skipped by a holdout that needs a missing identity don't contribute causes, as for feature enrollment. The holdout decides before the conditions, so the SDK stops there.
2. A cause from the flag's own definition still counts. A load-time definition check already reports it, and it tells the caller that passing the identity won't make the flag resolvable locally.
3. Alternative considered: read the skipped conditions for the highest cause. It costs filter evaluation, and dependency evaluation, for a flag that can't resolve locally, and it makes the reason depend on targeting the evaluator never applies. Most SDKs already don't do it.
