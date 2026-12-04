## 1. Spec delta

- [x] 1.1 Modify **Unsupported property-filter types are inconclusive**: an omitted, JSON `null` or empty-string `type` is unsupported in flag conditions and cohort leaves
- [x] 1.2 Update the matching scenarios in `acceptance/private/local-feature-flag-evaluator.feature`
- [x] 1.3 Note in **Experiment holdouts precede release conditions** and **Feature enrollment precedes holdouts and release conditions** that an untyped condition filter keeps the flag inconclusive
- [x] 1.4 Modify **Flag dependency filters compare evaluated flag values**: a dependency on a flag with an untyped condition filter is unresolved, even when that flag is inactive

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 posthog-sdk-test-harness: change `missing_null_or_empty_type_is_person` to expect inconclusive
- [ ] 3.2 SDKs that match an untyped filter as a person filter treat it as unsupported
