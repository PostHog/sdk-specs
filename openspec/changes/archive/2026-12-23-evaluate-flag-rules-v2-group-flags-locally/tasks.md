## 1. Group flags

- [x] 1.1 Add "Group flags are evaluated for the group key" to `flag-rules-v2-local-evaluation`, with scenarios for a missing key, a numeric key, the holdout, the properties of the flag's own group type, a missing property, `$group_key` and a group type that the definitions do not name.
- [x] 1.2 Narrow what "Closed parsing of config version 2 documents" rejects, and point the evaluation, outcome and evidence requirements to the new one.
- [x] 1.3 Add the group type that the definitions do not name to the causes of `unsupported_definition` in `evaluate-flags`.
- [x] 1.4 Update `acceptance/private/flag-rules-v2-local-evaluation.feature`. Its new scenarios use existing steps only.
- [x] 1.5 Run `openspec validate evaluate-flag-rules-v2-group-flags-locally --strict` and resolve all issues.

## 2. Archive

- [x] 2.1 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.

## 3. Follow-ups outside this change

- [ ] 3.1 posthog-sdk-test-harness pins the merge commit of this change and releases contract 14.1.0.
- [ ] 3.2 posthog-python and posthog-node evaluate group flags locally and move their harness image to contract 14.1.0.
