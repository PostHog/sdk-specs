## 1. Define and apply the contract

- [x] 1.1 Compare how the server SDKs choose the reason when a holdout needs a missing identity.
- [x] 1.2 Add the rule to the holdout membership requirement in `local-feature-flag-evaluator`.
- [x] 1.3 Add a matching Gherkin scenario to the local evaluator acceptance feature.
- [x] 1.4 Sync the delta into the canonical spec and archive the change.
- [x] 1.5 Run `openspec validate --specs --strict`.

## 2. Follow-up outside this change

- [x] 2.1 Update posthog-rs, which reads the skipped release conditions for this reason (PostHog/posthog-rs#412).
