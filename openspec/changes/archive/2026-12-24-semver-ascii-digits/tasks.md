## 1. Spec delta

- [x] 1.1 Modify "Semantic-version criteria use consistent normalization and range matching" in `openspec/specs/local-feature-flag-evaluator/spec.md` to require ASCII decimal digits
- [x] 1.2 Add the three non-ASCII-digit rows to the direct-comparison scenario

## 2. Acceptance features

- [x] 2.1 `acceptance/private/local-feature-flag-evaluator.feature`: add the same three rows to "Direct semantic-version comparison uses normalized total ordering"

## 3. Validation and archive

- [x] 3.1 Check the rule against the existing ASCII wording of the numeric-comparison requirement
- [x] 3.2 Archive the change under `openspec/changes/archive/`
