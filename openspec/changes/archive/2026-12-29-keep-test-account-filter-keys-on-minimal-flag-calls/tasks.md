## 1. Spec delta

- [x] 1.1 Add the `Per-team keep list for minimal flag-called events` requirement with the field names, the gate rule, the allowlist rule, the lifecycle rules, the server-side note, and its scenarios
- [x] 1.2 Modify `Minimal event mode for non-experiment flags` so the gate, strip, and persistence rules name the keep list, with every category and scenario copied unchanged
- [x] 1.3 Modify `External flag definition cache providers` in `flag-definition-loader` so the shared cache carries `minimal_flag_called_events_keep`
- [x] 1.4 Modify `Loading the version 2 feed` in `flag-rules-v2-local-evaluation` so the version 2 feed carries the list
- [x] 1.5 Modify `Exposure capture is built in one best-effort step` in `experiment-exposure` so the event-build step takes the list
- [x] 1.6 Modify `session-replay-debug-properties` and `capture` so their rules for a minimized event except a key that the keep list names

## 2. Validation

- [x] 2.1 Run `openspec validate keep-test-account-filter-keys-on-minimal-flag-calls --strict` and `openspec validate --specs --strict` and resolve any errors
- [x] 2.2 Apply and archive the change before merge, as AGENTS.md requires, to sync the deltas into `openspec/specs/`

## 3. Downstream follow-up (separate changes, not this one)

- [ ] 3.1 posthog/posthog: compute the list from `test_account_filters` and send it on `/flags` v2 and v4 and on the definitions payload
- [ ] 3.2 posthog-js: read `minimalFlagCalledEventsKeep`, store it with the gate, and add it to the minimal allowlist for browser, Node and React Native
- [ ] 3.3 posthog-ios and posthog-android: read and store the list and add it to the minimal allowlist
- [ ] 3.4 Server SDKs (python, go, ruby, php, dotnet, rs, java, node): read the list from `/flags` and the definitions payload, and round-trip `minimal_flag_called_events_keep` through external cache providers
- [ ] 3.5 Acceptance harness: bind the steps that set `minimalFlagCalledEventsKeep` and `minimal_flag_called_events_keep`, then move the scenarios into `acceptance/private/feature-flag-called-tracker.feature`
- [ ] 3.6 posthog-sdk-test-harness: add the optional `minimal_flag_called_events_keep` (array of strings) to `contracts/feature_flag_rules_v2/schemas/definitions_v2.schema.json`, which rejects unknown top-level fields, before the server sends the field on the version 2 feed
- [ ] 3.7 posthog.com: add `minimal_flag_called_events_keep` to the external cache provider docs that list `minimal_flag_called_events`, when the server SDK changes ship
