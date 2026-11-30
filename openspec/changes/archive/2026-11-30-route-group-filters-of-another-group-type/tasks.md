## 1. Define and apply the contract

- [x] 1.1 Compare how the flags service and SDKs route a group filter of another group type.
- [x] 1.2 Add the rule to the per-condition aggregation requirement in `local-feature-flag-evaluator`.
- [x] 1.3 Add matching Gherkin scenarios to the local evaluator acceptance feature.
- [x] 1.4 Sync the delta into the canonical spec and archive the change.
- [x] 1.5 Run `openspec validate --specs --strict`.

## 2. Follow-up outside this change

- [ ] 2.1 Align posthog-dotnet and posthog-php, which fall back to `/flags` for these cases.
- [ ] 2.2 Route the filter to its own group type in posthog-python, posthog-ruby, posthog-js and posthog-elixir.
