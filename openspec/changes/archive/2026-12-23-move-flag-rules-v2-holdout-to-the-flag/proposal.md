## Why

Contract 14.0.0 of the public rules v2 contract in posthog-sdk-test-harness moves the holdout of a config version 2 flag from the experiment rule to the flag. The holdout keeps a group of people on the flag's default value. On a rule it covers only that rule, so the same person can still get a value from a release rule, or from the rule that ships the experiment's winner. On the flag it covers everything the flag returns.

"Closed parsing of config version 2 documents" says that this spec moves to a later major version of the contract only in a change of its own. This is that change.

## What Changes

- `flag-rules-v2-local-evaluation`:
  - "Closed parsing of config version 2 documents" accepts the optional `holdout` of the document. A null `holdout`, or a `holdout` on a rule, makes the document unsupported.
  - "Ordered evaluation of config version 2 flags" checks the holdout before any rule. A held-out person gets the flag's default value with the reason code `holdout` and no rule, also when a rule needs a property that the caller did not supply.
  - "Dates are read in the project's timezone" and "Evidence for the harness capability" name contract 14.0.0. Their rules do not change.
- `feature-flag-called-tracker`:
  - "Config version 2 attribution on `$feature_flag_called`": the event of a `holdout` record has no rule ID or rule type, even when the record names a rule.
  - "Config version 2 dedupe key": the key does not change. Its examples no longer give a holdout a rule, and the text says that a change of the flag's rules does not change the key of an identity that stays held out. A new example changes only the reason code.
- `experiment-exposure`: the holdout scenario of "Experiment exposure trigger" no longer names a rule. A holdout still sends no exposure.
- `local-feature-flag-evaluator`: "The config version selects the evaluator" cites contract 14.0.0. The rule does not change. Holdouts of config version 1 flags do not change.
- The acceptance features follow. `migration/yaml-parity-v1/remote-flags-v4-legacy-getter.feature` and `remote-flags-v4-legacy-payload.feature` are regenerated from the contract.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flag-rules-v2-local-evaluation`: **Closed parsing of config version 2 documents**, **Ordered evaluation of config version 2 flags**, **Dates are read in the project's timezone** and **Evidence for the harness capability**.
- `feature-flag-called-tracker`: **Config version 2 attribution on `$feature_flag_called`** and **Config version 2 dedupe key**.
- `experiment-exposure`: **Experiment exposure trigger**.
- `local-feature-flag-evaluator`: **The config version selects the evaluator**.

## Impact

- Specs, acceptance features and two generated features. No SDK code changes in this repository.
- An SDK that evaluates config version 2 flags locally moves its parser, its evaluator and its harness image to contract 14.0.0 in one change. Until then its closed parser rejects the new field, so the flag falls back to the flags service in auto mode and has no value in local-only mode.
- An SDK that only reads `/flags?v=4` records already sends the right event for a `holdout` record without a rule. It changes only to drop a rule that such a record names.
- posthog-sdk-test-harness checks the two generated features against the specs commit that it pins, so its contract 14.0.0 change merges after this one.
