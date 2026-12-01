## Why

The spec says a holdout is checked before the release conditions, and that a holdout that needs a missing identity (a device-bucketed person flag without a device id, or a group flag without a usable group key) is inconclusive. It does not say which unresolved reason the SDK reports when a release condition also has a cause.

The reason precedence in `evaluate-flags` (`experience_continuity` > `unsupported_definition` > `unresolved_dependency` > `missing_context`) can be read two ways here:

- The holdout stops evaluation, so only the flag's own definition counts. A definition cause such as `unsupported_definition` outranks `missing_context`, but `unresolved_dependency`, which comes only from evaluating a dependency, does not apply.
- The SDK reads the skipped release conditions to find a higher cause, so `unresolved_dependency` can win.

posthog-go, posthog-ruby, posthog-php, posthog-dotnet and posthog-server use the first reading. posthog-rs used the second. The same flag can report different reasons in different SDKs.

The spec already uses the first reading for feature enrollment: "Holdouts and release conditions skipped by the enrollment check SHALL NOT contribute unresolved causes." This change applies the same rule to a holdout that needs a missing identity.

Found while reviewing PostHog/posthog-php#337.

## What Changes

- When a holdout needs a missing identity, the release conditions it skips SHALL NOT contribute causes that depend on the call. The flag reports `missing_context`, unless a cause from the flag's own definition outranks it (`experience_continuity`, `unsupported_definition`). Static causes in the skipped conditions, found without evaluating any filter, dependency, or cohort, count as the flag's own definition. The SDK SHALL NOT evaluate the skipped conditions, or the flags they depend on, to find a reason.
- A spec scenario and an acceptance scenario cover a device-bucketed flag with a 20% holdout, no device id, and a condition that depends on an unresolved flag.

## Capabilities

### Modified Capabilities

- `local-feature-flag-evaluator`: the holdout membership requirement.

## Impact

posthog-rs reads the skipped release conditions for this reason and needs a change. The other server SDKs already follow the rule. The flag value and remote fallback do not change; only the reason in `unresolved_flags` does.

## Non-goals

No change to holdouts that have their identity, or to a 0% holdout, which needs none. No change to the reason precedence itself.
