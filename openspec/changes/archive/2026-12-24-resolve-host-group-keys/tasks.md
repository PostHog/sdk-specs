## 1. Spec delta

- [x] 1.1 Modify "Group keys are rendered for bucketing like the flags service" in `openspec/specs/local-feature-flag-evaluator/spec.md` with the resolution step and the `@host_group_keys_capable` tag
- [x] 1.2 Add the two host-value scenarios to that requirement

## 2. Acceptance features

- [x] 2.1 `acceptance/private/local-feature-flag-evaluator.feature`: add the two `@host_group_keys_capable` scenarios
- [x] 2.2 Note the steps no adapter binds yet: "local feature flag "company-beta" is evaluated with group "company" set to a host value that a flags request carries as the text "acme"" and its JSON-object counterpart

## 3. Validation and archive

- [x] 3.1 Review the merged SDK fixes for a common rule rather than a per-SDK one
- [x] 3.2 Archive the change under `openspec/changes/archive/`
