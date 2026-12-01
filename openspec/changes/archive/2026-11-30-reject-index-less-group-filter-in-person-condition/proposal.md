## Why

The spec says a `type: "group"` filter without `group_type_index` reads the group type of the condition's effective aggregation. It doesn't say what happens when that condition is person-aggregated, so there is no group type to read.

The flags service gives such a filter no properties. `PropertyFilter::group_filter_index` returns `None` when neither the filter nor the condition has a group type index, and `PropertyContext::resolve_for_filter` then returns an empty map. Every key reads as absent, so `exact` never matches and `is_not_set` always does, whatever the request supplies.

At least two SDKs read the person properties for this filter instead: posthog-php before PostHog/posthog-php#328 and posthog-go. When the caller supplies the same key as a person property, they return a definitive local result that `/flags` contradicts. For example, person property `tier` set to `enterprise` makes `exact "enterprise"` match locally, while the flags service returns no match.

Found while reviewing PostHog/posthog-php#328.

## What Changes

- In a person-aggregated condition, a `type: "group"` filter that omits `group_type_index` is inconclusive with the `unsupported_definition` cause, even when its key is listed as known absent. The SDK doesn't match it against person properties or the properties of any group. The flag falls back to `/flags`.
- A spec scenario and an acceptance scenario cover `exact` and `is_not_set` with the key supplied as both a person property and a group property.

## Capabilities

### Modified Capabilities

- `local-feature-flag-evaluator`: the per-condition aggregation requirement.

## Impact

SDKs that match this filter against person properties or a group's properties need a change. The filter is rare: the PostHog app sets `group_type_index` on group filters, so it only appears in old or hand-written definitions. Flags that use it make one more `/flags` request, and `/flags` returns the flags service's result.

## Non-goals

No change to a group filter without an index in a group-aggregated condition, which keeps reading the condition's group type. No change to filters that set `group_type_index`.
