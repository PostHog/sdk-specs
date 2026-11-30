## Context

In PostHog/posthog `rust/feature-flags/src/flags/`:

- `PropertyFilter::group_filter_index` (`property_filter.rs`) returns the filter's own `group_type_index` when it has one.
- `PropertyContext::resolve_for_filter` (`flag_matching.rs`) reads the property map for that index, or an empty map when the request loaded none.
- `condition_property_type_needs` loads group properties for each index a condition's filters name. `get_group_properties` merges stored and supplied properties for that group type and removes its listed keys. `resolve_group_overrides` returns no overrides when the mapping has no entry for the index.
- `filter_needs_partial_props` decides whether a missing key fails closed. It returns `false` without group context and when the group type has no usable key, so a missing key reads as absent. It returns `true` when the mapping has no entry for the index but the request has group context, so the filter doesn't match. It returns `true` while that group type's stored properties are pending.
- `request_has_group_context` is a usable key in `groups`, or a group property override other than a `$group_key` with an unusable value. `handler/properties.rs` copies every request group key into the overrides as `$group_key`.

## Decisions

1. Follow the flags service in every case instead of falling back. posthog-go and posthog-rs already do, and each case has a definite service answer that a local evaluator can compute from the request alone.
2. A group type with a usable key and no supplied properties or listing stays inconclusive. The service would load stored properties that the SDK doesn't have.
3. Alternative considered: fall back to `/flags` for every case, as posthog-dotnet and posthog-php do. That is always correct, but costs a request for results the SDK can compute.
