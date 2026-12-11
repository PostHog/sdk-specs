## 1. Spec delta

- [x] 1.1 Rename "Dates are read in UTC" in `flag-rules-v2-local-evaluation` to "Dates are read in the project's timezone" and rewrite it: dates without an offset and relative dates in a known timezone, `missing_context` without one.
- [x] 1.2 Add the feed's `timezone` to "Loading the version 2 feed", the evaluator inputs of "Ordered evaluation of config version 2 flags", the outcome table of "Local outcomes use the existing fallback paths" and the replay of "Evidence for the harness capability".
- [x] 1.3 Add "Definition snapshots retain the project's timezone" to `flag-definition-loader`.
- [x] 1.4 Add "Config version 1 dates use the project's timezone" to `local-feature-flag-evaluator`.
- [x] 1.5 Extend `missing_context` in "Snapshot unresolved flag reporting" of `evaluate-flags` to a config version 2 date that needs a timezone the SDK does not know, as that requirement asks of a new cause.

## 2. Contract

- [x] 2.1 Release contract 13.1.0 (posthog-sdk-test-harness#126) and point this change at the release: the contract version in the delta specs and the feature headers, and `"timezone":"UTC"` in the feature's copies of the mixed feed.

## 3. Acceptance

- [x] 3.1 Add the project's timezone scenarios: a known Europe/Oslo timezone and an unknown one in `acceptance/private/flag-rules-v2-local-evaluation.feature`, and a config version 1 date in `acceptance/private/local-feature-flag-project-timezone.feature`. They use only steps that posthog-sdk-test-harness binds.
- [x] 3.2 Serve each corpus case's timezone in the harness's local evaluation suite (posthog-sdk-test-harness#126, released in 1.43.0). Against posthog-python 8.14.0, its `project_timezone` tests, the Europe/Oslo cases and the unknown-timezone cases pass; these features' scenarios run where an SDK binds them.

## 4. Validation and archive

- [x] 4.1 Run `openspec validate add-local-evaluation-project-timezone --strict`.
- [x] 4.2 Archive the change, syncing the deltas into `openspec/specs/`. `openspec archive` appends the renamed requirement at the end of `flag-rules-v2-local-evaluation`; move it back to where "Dates are read in UTC" was, before "Evidence for the harness capability".
- [x] 4.3 Run `openspec validate --specs --strict`.
