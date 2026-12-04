## Why

The scenario "A device-bucketed person flag without a device id is inconclusive" makes every person condition on a device-bucketed flag inconclusive when the call has no device id. The flags service is narrower. Since PostHog/posthog#100512 it withholds a person condition only when the bucketing hash decides the outcome (`condition_needs_bucketing_hash` in `rust/feature-flags/src/flags/flag_operations.rs`). A condition at 100% rollout with no variant split, or with a pinned variant, matches the same for everyone, so the server evaluates it without a device id.

An SDK that follows the current spec falls back to `/flags`, or leaves the flag unresolved in local-only mode, for a condition the server resolves without a hash. posthog-go follows the server (PostHog/posthog-go#496). posthog-python (`resolve_bucketing_value`) and posthog-node (`getPersonBucketingValue`) follow the spec.

## What Changes

- Without a device id, a person-aggregated condition on a device-bucketed flag SHALL be inconclusive with `missing_context` only when the bucketing hash decides its outcome. The rule copies `condition_needs_bucketing_hash`: a rollout below 100%, or a variant assigned by hash when the first variant with a positive share has less than 100%.
- A condition that doesn't need the hash SHALL be evaluated locally, and a hash of the distinct id or an empty string SHALL NOT decide any condition. An empty device id counts as missing.
- The spec scenario and the evaluate-flags reason row name a partial rollout, so they still describe an inconclusive flag. A new scenario covers the conditions that resolve locally.

## Capabilities

### Modified Capabilities

- `local-feature-flag-evaluator`: the per-condition aggregation requirement.
- `evaluate-flags`: the reason example for a missing device id.

## Impact

posthog-python, posthog-node and the other server SDKs that treat every such condition as inconclusive should resolve hash-independent conditions locally. The change only lets more flags resolve locally, with the value the server returns. The harness's missing-device-id cases use partial rollouts and variant splits, so they still hold.

## Non-goals

No change to holdouts, which hash the flag-level identity unless the exclusion percentage is 0 or 100 and still apply before the conditions, or to group-aggregated conditions, which bucket on the group key.
