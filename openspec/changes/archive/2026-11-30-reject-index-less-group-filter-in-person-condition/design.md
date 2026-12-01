## Context

`rust/feature-flags/src/flags/property_filter.rs` in PostHog/posthog: `PropertyFilter::group_filter_index` returns `self.group_type_index.or(effective_aggregation)` for a group filter. In a person-aggregated condition, the effective aggregation is `None`, so a group filter without its own index gets `None`.

`rust/feature-flags/src/flags/flag_matching.rs`: `PropertyContext::resolve_for_filter` maps a `Group` filter with no index to `EMPTY_PROPERTY_MAP`. `condition_property_type_needs` loads no group properties for it, and `filter_needs_partial_props` returns `false`, so `match_property` reads the missing key as unset instead of failing closed.

## Decisions

1. Make the filter inconclusive with `unsupported_definition` instead of copying the service's empty-map result. The service result comes from a missing index, not from a rule anyone chose, and the PostHog app does not create such filters. Falling back to `/flags` returns the service's answer today and does not lock SDKs into the empty-map behavior if the service changes.
2. Alternative considered: match against no properties, as the service does. A known-absent-style table would then resolve `is_not_set` and the `not_*` operators to `true` and the other operators to `false` locally. It saves one request for a rare definition, but it encodes an accidental service behavior into every SDK.
3. A known-absent listing does not resolve the filter. The filter has no group type, so neither the person listing nor a group listing applies to it.
