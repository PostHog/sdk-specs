## Why

The property-filter type table says an SDK matches a filter whose `type` is omitted, JSON `null` or an empty string as a `person` filter. The flags service doesn't. An SDK that follows the table resolves a flag locally that `/flags` doesn't resolve.

Untyped filters do reach SDKs. Django requires `type` when a flag is saved ([`filters_schema.py`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/products/feature_flags/backend/api/filters_schema.py#L281-L284)), but stored flags can predate that check, and `/flags/definitions/` serves older stored filters as they are: [`validate_legacy_filters`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/products/feature_flags/backend/legacy_definitions.py#L19-L44) only checks `flag` and `cohort` filters.

The flags service (PostHog/posthog `c284bc8adca`) reads them like this:

- **Flag condition filter.** [`PropertyFilter.prop_type`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/properties/property_models.rs#L136-L145) has no `#[serde(default)]`, so the field is required. The [`#[default]` on `PropertyType::Person`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/properties/property_models.rs#L55-L58) only affects `Default::default()`, not deserialization. A missing `type` fails with ``missing field `type```, `"type": null` fails, and `""` is an unknown variant.
- **The whole flag is skipped.** [`LenientFlags`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/flags/feature_flag_list.rs#L87-L122), which the serving read uses in [`flag_service.rs`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/flags/flag_service.rs#L257-L260), drops a flag it can't deserialize. `/flags` returns no value for it and sets [`errors_while_computing_flags`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/handler/flags.rs#L475). The service's own fixture for an unparseable flag is an untyped filter, [`{"key": "email", "value": "a@example.com"}`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/utils/test_utils.rs#L111-L116).
- **Dynamic-cohort leaf.** An untyped leaf doesn't parse as `Filter(PropertyFilter)` or `MalformedKnownType`, so it becomes [`CohortValuesItem::Unsupported`](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/cohorts/cohort_models.rs#L272-L322), which [never matches](https://github.com/PostHog/posthog/blob/c284bc8adca2bc1a4464929e315c299b4ce59480/rust/feature-flags/src/cohorts/cohort_operations.rs#L393-L394).

For `{"key": "plan", "value": "pro"}` and person property `plan: "pro"`, the current spec gives `true` locally, while `/flags` returns no value and reports an error.

`defer-unsupported-filter-types` kept the person-filter rule because "the flags service never sends any of the three" and changing it "would turn conclusive flags inconclusive". The service does receive these filters: it skips the flag. So a conclusive local result is one `/flags` never gives.

## What Changes

- **Unsupported property-filter types are inconclusive**: a `type` that is omitted, JSON `null` or an empty string is an unsupported type, inconclusive with `unsupported_definition`, in flag conditions and in dynamic-cohort leaves. The table row that matched it as a `person` filter is removed. In a flag condition it makes the whole flag inconclusive once the definition is loaded, because the service skips the whole flag when it parses the definitions. That check runs before the inactive-flag check, feature enrollment, holdout membership, and any condition, so none of them, nor another matching condition, a false sibling filter, or `early_exit`, resolves the flag. The holdout and enrollment requirements say so too. A flag that depends on it is unresolved with `unresolved_dependency`, even when the referenced flag is inactive, because the service lists the dependent in `flags_with_missing_deps` and fails it closed. An untyped cohort leaf stays one inconclusive leaf.
- The person `created_at` scenario keeps only `type: "person"`. New scenarios cover an untyped flag filter, including with the key listed as known absent, with a later catch-all condition, with a false sibling filter, and on an inactive, enrollment, or 100% holdout flag, a dependency on an inactive flag with an untyped filter, and an untyped cohort leaf.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `local-feature-flag-evaluator`: **Unsupported property-filter types are inconclusive**, **Flag dependency filters compare evaluated flag values**, **Experiment holdouts precede release conditions**, and **Feature enrollment precedes holdouts and release conditions**.

## Impact

A flag with an untyped filter in any condition falls back to `/flags`, which returns no value for it, or stays unresolved in local-only mode, even when another condition or filter would decide it locally. An untyped cohort leaf is one inconclusive input under the existing composition rules. That is stricter than the service's non-match, but it never gives a local result the service contradicts. A known-absent listing never resolves an untyped filter, because the type is checked before the known-absent table.

SDKs that match untyped filters as person filters need a follow-up, and so does the harness case `feature_flags_unsupported_filter_types` › `missing_null_or_empty_type_is_person`.
