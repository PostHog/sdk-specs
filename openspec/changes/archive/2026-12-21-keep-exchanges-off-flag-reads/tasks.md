## 1. Spec delta

- [x] 1.1 Add "Flag reads do not wait for exchanges after the first" to `openspec/specs/workload-identity/spec.md`, after "One exchange at a time"
- [x] 1.2 Sync the modified "One exchange at a time" and "Unauthorized definitions responses"

## 2. Acceptance features

- [x] 2.1 `acceptance/private/workload-identity.feature`: add the rule "Flag reads do not wait for exchanges after the first" with the two scenarios of the requirement
- [x] 2.2 Note the steps no adapter binds yet: "the flag read should return before the token exchange completes", "the token exchange has finished" and "the SDK runs a load that a flag read starts on that read's thread"

## 3. Validation and archive

- [x] 3.1 Run `openspec validate keep-exchanges-off-flag-reads --strict --no-interactive`
- [x] 3.2 Archive the change under `openspec/changes/archive/`
- [x] 3.3 Run `openspec validate --specs --strict --no-interactive` after the sync
