## Context

PostHog's event store drops a fixed list of top-level event properties when it writes an event. Some keys on that list come from SDKs, some from PostHog's own pipeline, and the AI content keys are stored with AI events instead. This change names the SDK-added keys that nothing stores and tells SDKs to stop adding them.

## Decisions

### One requirement in `capture` lists every property

Every event passes through capture, including `$feature_flag_called`, `$experiment_exposure` and minimized flag-called events, so one list in `capture` covers them all. The flag, bootstrap and exposure specs point to it instead of repeating the list.

### The SDK stops adding the properties and leaves the caller's values alone

The rule restricts what the SDK adds from its own state. A caller who puts `$active_feature_flags` in a capture call, registers it, or adds it in `before_send` gets it sent, as with any other caller property. Stripping it would contradict **Caller-supplied event properties take precedence** and the `before_send` contract. The event store drops the value anyway.

### `$feature/<key>` stays

The event store keeps flag values: it gathers `$feature/<key>` properties into a map of flag values. Insights, experiments and breakdowns read them. Only the list of enabled flags and the payloads go.

### No switch

PostHog has no per-project setting for this, and the event store has no per-project opt-out, so the spec adds no SDK option. A customer who needs a payload on an event can still add it as a custom property under another name.

### The empty-variant requirement is removed, not rewritten

**Empty variant is not an active feature flag** only governed membership in `$active_feature_flags`. Its other clause, that `$feature/<key>` keeps `""`, moves into the new requirement's client scenario.

## Risks

- A customer who queries `$active_feature_flags` or a payload property on the older event store loses the value once their SDK upgrades. The rollout condition in the proposal holds the SDK releases until every project uses the store that already drops them.
- `$surveys_activated` and the product tour keys are browser persistence state. posthog-js already hides the tour keys. Hiding `$surveys_activated` keeps it in persistence, where survey display reads it.
