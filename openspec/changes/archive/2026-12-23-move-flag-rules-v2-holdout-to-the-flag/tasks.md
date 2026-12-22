## 1. Contract 14.0.0

- [x] 1.1 Move the holdout to the flag in `flag-rules-v2-local-evaluation`, with scenarios for a holdout on a rule, a held-out person before each kind of rule, and a person outside the holdout.
- [x] 1.2 Remove the rule from the holdout outcome in `feature-flag-called-tracker` and `experiment-exposure`.
- [x] 1.3 Name contract 14.0.0 in the requirements that name the contract version an SDK follows, and leave the version that introduced a rule where the text is about its history.
- [x] 1.4 Update the acceptance features, and regenerate `migration/yaml-parity-v1/remote-flags-v4-legacy-getter.feature` and `remote-flags-v4-legacy-payload.feature` with `bin/update-flags-v4-features.py` of posthog-sdk-test-harness.
- [x] 1.5 Run `openspec validate move-flag-rules-v2-holdout-to-the-flag --strict` and resolve all issues.

## 2. Archive

- [x] 2.1 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.

## 3. Follow-ups outside this change

- [ ] 3.1 posthog-sdk-test-harness pins the merge commit of this change and releases contract 14.0.0.
- [ ] 3.2 posthog-python and posthog-node move their parser, evaluator, events and harness image to contract 14.0.0.
