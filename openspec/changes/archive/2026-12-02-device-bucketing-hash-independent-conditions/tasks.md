## 1. Define and apply the contract

- [x] 1.1 Compare the spec with the flags service (`condition_needs_bucketing_hash`, PostHog/posthog#100512) and the server SDKs.
- [x] 1.2 Narrow the missing-device-id rule in the `local-feature-flag-evaluator` per-condition aggregation requirement.
- [x] 1.3 Update the matching scenarios in the spec and in `acceptance/private/local-feature-flag-evaluator.feature`, and the reason example in `evaluate-flags`.
- [x] 1.4 Sync the delta into the canonical specs and archive the change.
- [x] 1.5 Run `openspec validate --specs --strict`.

## 2. Follow-up outside this change

- [ ] 2.1 posthog-python (`resolve_bucketing_value`), posthog-node (`getPersonBucketingValue`) and posthog-elixir (`bucketing_value`) resolve hash-independent conditions locally.
- [x] 2.2 posthog-go follows the server (PostHog/posthog-go#496).
