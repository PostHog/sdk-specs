## 1. Define and apply the contract

- [x] 1.1 Compare how the flags service and SDKs route a group filter without `group_type_index` in a person condition.
- [x] 1.2 Add the rule to the per-condition aggregation requirement in `local-feature-flag-evaluator`.
- [x] 1.3 Add a matching Gherkin scenario to the local evaluator acceptance feature.
- [x] 1.4 Sync the delta into the canonical spec and archive the change.
- [x] 1.5 Run `openspec validate --specs --strict`.

## 2. Follow-up outside this change

- [ ] 2.1 Update the local-evaluation SDKs that match this filter against person properties, such as posthog-go.
