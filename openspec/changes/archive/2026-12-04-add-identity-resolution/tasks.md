## 1. Evidence

- [x] 1.1 Read the ingestion code for each requirement in `PostHog/posthog` at `a72164e1387` and record file and line in `design.md`
- [x] 1.2 Read the existing specs: `identify`, `alias`, `reset`, `bootstrap`, `capture` and `create-person-profile`

## 2. Spec delta

- [x] 2.1 Write the delta spec for `identity-resolution` with eight requirements and their scenarios
- [x] 2.2 Add `acceptance/private/identity-resolution.examples.json` with one or more cases for each scenario
- [x] 2.3 Check that every scenario title has a case and every case names a scenario
- [x] 2.4 Add cases that mirror the identity scenarios in `acceptance/public/identify.feature`, `alias.feature` and `create-person-profile.feature`

## 3. Sync and discoverability

- [x] 3.1 When syncing, write the Purpose, Applicability, Terms, Interactions and Known sharp edges sections of `openspec/specs/identity-resolution/spec.md`
- [x] 3.2 Add "Identity Resolution" to the capability table in `README.md`

## 4. Validation and archive

- [x] 4.1 Run `openspec validate add-identity-resolution --strict`
- [x] 4.2 Archive the change, then run `openspec validate --specs --strict`

## 5. Follow-ups (separate changes, not this one)

- [ ] 5.1 `PostHog/posthog`: a contract test that replays `identity-resolution.examples.json` through person processing
- [ ] 5.2 Decide how that test gets the file: pinned revision, vendored copy with a drift check, or submodule
- [ ] 5.3 `alias`: decide the direction of server `alias` and fix `acceptance/public/alias.feature`
- [ ] 5.4 `identify`: decide what a second client `identify` with a different ID and no `reset` does
- [ ] 5.5 `identify`: decide whether server `identify` takes an optional anonymous ID
- [ ] 5.6 `identify`: decide what replaces the personless server `$identify`, which ingestion drops
- [ ] 5.7 Journey scenarios that replay the events an SDK sends against this contract
- [ ] 5.8 A CI check in this repo that matches the examples file to the scenario titles
- [ ] 5.9 Trace the ordering guarantee end to end and add it as a requirement, or record that there is none
