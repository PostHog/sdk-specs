## Why

The spec's property-filter type table says an SDK evaluates every `flag` filter as a flag dependency, including a leaf inside a dynamic cohort. The flags service doesn't. `cohort_operations.rs` in `rust/feature-flags` only special-cases `cohort` leaves. Every other leaf, `type: "flag"` included, goes to the ordinary property matcher. That matcher rejects `flag_evaluates_to` (`property_matching.rs`), and `evaluate_property_with_negation` turns the error into `false` before applying `negation`.

Running the service's `evaluate_dynamic_cohorts` (PostHog/posthog `d72ad144b3c`, 2026-11-30) gave these results:

| Cohort leaf | Result |
| --- | --- |
| `flag_evaluates_to`, value `true` or `false`, with or without a matching person property | `false` |
| `flag_evaluates_to`, negated | `true` |
| `exact`, person property under the leaf's key `true` | `true` |
| `exact`, person property `false` or missing | `false` |
| negated `flag_evaluates_to` without a `key`, with `key: null`, or with an array key | `CohortFiltersParsingError` |
| negated `flag_evaluates_to` with a string or numeric key | definitive |

An SDK that resolves the dependency, as the spec says now, can return `true` where `/flags` returns `false`. The cohort API only accepts `behavioral`, `cohort`, `person` and `person_metadata` leaves, so this mainly affects older stored cohorts.

## What Changes

- **Unsupported property-filter types are inconclusive**: a dynamic-cohort leaf of type `flag` is an exception to the type table. `flag_evaluates_to` is a definitive no-match before `negation`, another operator matches person properties under the leaf's key, and a leaf without a string or numeric `key` makes the cohort inconclusive with `unsupported_definition`.
- Scenarios for each case.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `local-feature-flag-evaluator`: **Unsupported property-filter types are inconclusive**.

## Impact

Flag dependencies in a flag's release conditions are unchanged. SDKs that evaluate a cohort `flag` leaf as a dependency (posthog-python and posthog-go at the time of writing) return a different result for these cohorts and need a follow-up. posthog-ruby (PostHog/posthog-ruby#396) and posthog-rs (PostHog/posthog-rs#407) already match the service.
