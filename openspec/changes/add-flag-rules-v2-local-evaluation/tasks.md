## 1. Evidence and proposal

- [x] 1.1 Read the public rules v2 contract in posthog-sdk-test-harness 1.37.0 (contract 10.2.0): the config schema, the literal registry and its version rule, the boolean, value and experiment corpora, the hash vectors and the definitions schemas.
- [x] 1.2 Read the files that posthog-sdk-test-harness#111 (harness 1.36.0) and #122 (harness 1.37.0) add: `rules/local_outcomes.json`, `corpus/v2_local_evaluation.json` and `fixtures/wire/definitions_feed.json`.
- [x] 1.3 Read the existing specs: `local-feature-flag-evaluator`, `flag-definition-loader`, `evaluate-flags`, `get-feature-flag-result`, `feature-flag-called-tracker` and `experiment-exposure`.
- [x] 1.4 Write the proposal, the design and the delta specs, and run `openspec validate add-flag-rules-v2-local-evaluation --strict`.

## 2. Settle the decisions

- [ ] 2.1 Settle the decisions in `design.md`, above all the cache field name (decision 9) and the harness capability name (decision 10), and update the delta specs and features for any change.
- [x] 2.2 Release contract 10.1.0 (posthog-sdk-test-harness#111) and point this change at the release: harness 1.36.0. The acceptance feature's copies of the feed fixture and the local cases match it.
- [x] 2.3 Pin in the contract the two outcomes this change decides beyond it: an inactive entry whose document is unsupported is `flag_disabled` (decision 6), and an unknown entry field outside `filters` is ignored (decision 11). Done in contract 10.2.0 (posthog-sdk-test-harness#122, harness 1.37.0) with the feed entries `retired-future-rule-type` and `future-entry-field`; the acceptance feature's feed copies and inactive-flag examples follow it.
- [x] 2.4 Require each predicate value in the shape its operator reads, so that every reader compares it as the flags service does. Done in contract 12.0.0 (posthog-sdk-test-harness#125, harness 1.39.0); the closed parsing requirement and the acceptance feature follow it.
- [ ] 2.5 Carry the project's timezone in the feed (decision 8): contract 12.1.0 (posthog-sdk-test-harness#126). Once it is released, point this change at that release: the contract version in the delta specs and the feature headers, and `"timezone":"UTC"` in the feature's copies of the mixed feed.

## 3. Acceptance and discoverability

- [x] 3.1 Add `acceptance/private/flag-rules-v2-local-evaluation.feature`, built on the contract's feed fixture and local cases: the `v=2` request on load and reload, the legacy body, every return type, unsupported entries in auto and local-only modes, group, cohort and flag targeting, missing context, inactive flags, both events, a bulk fallback, dates in the project's timezone and without one, exact matching by the snapshot's matching version and a dependency on a config version 2 flag. The case of a key listed as known absent is `acceptance/private/flag-rules-v2-known-absent.feature`, because it also requires `feature_flags_known_absent_v1`.
- [x] 3.2 Rewrite the two local scenarios of `acceptance/private/experiment-exposure.feature` with concrete definitions, and move them to a Rule of `acceptance/private/flag-rules-v2-local-evaluation.feature`, whose Background needs no fixture controls, in place of their `@v2_local_evaluation_capable` tag.
- [x] 3.3 Add the shared cache scenarios to `acceptance/private/flag-definition-loader.feature`, and a manual reload with a conditional request to `acceptance/private/flag-rules-v2-local-evaluation.feature`.
- [ ] 3.4 Bind the new steps in posthog-sdk-test-harness (a definitions document for `v=2` requests with an optional ETag, a local evaluation setup that allows a remote fallback, the definitions query check, the absent event property, a reload answered with 304, the `If-None-Match` check and the check that every later definitions request got 304; posthog-sdk-test-harness#123), run the features against a reference SDK, and then replace the feature-level `@server` with `@sdk:server` on each feature whose scenarios all pass. `flag-rules-v2-known-absent.feature` keeps `@server` until an SDK declares `feature_flags_known_absent_v1`. The new scenarios of `flag-definition-loader.feature` also need that feature's steps, most of which the harness does not bind yet. The conditional-request scenario covers a manual reload only: a scenario for a timed poll needs a harness binding with a public polling-interval setting, which the harness does not have.
- [ ] 3.5 When syncing, write the Purpose and Applicability sections of `openspec/specs/flag-rules-v2-local-evaluation/spec.md`, and add "Flag Rules V2 Local Evaluation" to the capability index in `README.md`. In `openspec/specs/local-feature-flag-evaluator/spec.md`, which a delta cannot change outside its requirements, scope Behavior step 3 ("Short-circuit inactive flags") to config version 1 and point it at "The config version selects the evaluator".
- [ ] 3.6 Replay the config fixtures of contract 12.0.0 in process, as "Evidence for the harness capability" requires, in posthog-python (PostHog/posthog-python#1324) and posthog-node (PostHog/posthog-js#5988).
- [x] 3.7 Add the project's timezone scenarios: a known Europe/Oslo timezone, an unknown one and a config version 1 date, in `acceptance/private/flag-rules-v2-local-evaluation.feature` and `acceptance/private/local-feature-flag-project-timezone.feature`. They use only steps that posthog-sdk-test-harness#123 binds; the harness serves each corpus case's timezone in posthog-sdk-test-harness#127.

## 4. Validation and archive

- [x] 4.1 Run `openspec validate add-flag-rules-v2-local-evaluation --strict` and resolve all issues.
- [ ] 4.2 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.
