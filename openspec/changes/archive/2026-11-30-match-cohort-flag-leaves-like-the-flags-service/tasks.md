## 1. Spec delta

- [x] 1.1 Modify **Unsupported property-filter types are inconclusive**: the `flag` type row and the dynamic-cohort `flag` leaf rules follow the flags service
- [x] 1.2 Add the matching scenarios to `acceptance/private/local-feature-flag-evaluator.feature`

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 SDKs that evaluate a cohort `flag` leaf as a dependency match the flags service instead
