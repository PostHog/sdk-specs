## 1. Contract 13.0.0

- [x] 1.1 Read the changeset of posthog-sdk-test-harness#128 and the contract in posthog-sdk-test-harness 1.42.0: the config schema, the literal registry and its version rule, the corpora, the local outcome table, the config fixtures and the mixed feed.
- [x] 1.2 Move "Closed parsing of config version 2 documents", "Ordered evaluation of config version 2 flags" and "Evidence for the harness capability" in `flag-rules-v2-local-evaluation`, and "The config version selects the evaluator" in `local-feature-flag-evaluator`, to contract 13.0.0, with scenarios for a null boolean default and for number strings that are not finite decimal numbers.
- [x] 1.3 Check that no spec or acceptance feature cites a corpus case that contract 13.0.0 removes, and that no document in the acceptance features changes validity between contracts 12.0.0 and 13.0.0. Point `acceptance/private/flag-rules-v2-local-evaluation.feature` at contract 13.0.0 and harness 1.42.0.
- [x] 1.4 Run `openspec validate move-flag-rules-v2-local-evaluation-to-contract-13 --strict` and resolve all issues.

## 2. Archive

- [ ] 2.1 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.

## 3. Follow-ups outside this change

- [ ] 3.1 posthog-python (PostHog/posthog-python#1356) and posthog-node (PostHog/posthog-js#6097) parse config version 2 documents by contract 13.0.0, and merge after this change.
