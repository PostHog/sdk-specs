## Why

Contract 14.1.0 of the public rules v2 contract in posthog-sdk-test-harness defines how a config version 2 flag that is assigned by a group type is evaluated. "Closed parsing of config version 2 documents" marks such a flag unsupported "until the contract defines how to evaluate" it. So each read of a group flag asks the flags service in auto mode, and has no value in local-only mode, although the caller passes the group that decides it.

## What Changes

- `flag-rules-v2-local-evaluation`:
  - The new requirement "Group flags are evaluated for the group key" says where the group key comes from, which values are a key, and that the key replaces the distinct ID in the hashes. Predicates read the properties of the flag's own group type, and `$group_key` is always known.
  - A group flag without a usable group key resolves locally to `null` with `missing_group_key`, without a request.
  - A group flag of a group type that the definitions do not name is unresolved with `unsupported_definition`, whatever groups the caller passed, as the released posthog-python and posthog-node do for a config version 1 group flag. The definitions and the flags service read the group types separately, so a local `missing_group_key` could be wrong for a new group type.
  - "Closed parsing of config version 2 documents" no longer rejects every group flag. A group flag stays unsupported when a predicate reads anything but the flag's own group, and a person flag when it has a `group` predicate. Cohort and flag predicates stay unsupported.
  - "Ordered evaluation of config version 2 flags" and "Local outcomes use the existing fallback paths" refer to the new requirement. The load-time warning covers a group type that the definitions do not name.
  - "Evidence for the harness capability" adds the group corpus to the replay. These requirements and "Dates are read in the project's timezone" name contract 14.1.0.
- `evaluate-flags`: "Snapshot unresolved flag reporting" lists the group type that the definitions do not name as a cause of `unsupported_definition`, and says that its rule for a missing group key covers config version 1 flags.
- The acceptance feature `acceptance/private/flag-rules-v2-local-evaluation.feature` follows.

Config version 1 group flags do not change. `experiment-exposure` and `feature-flag-called-tracker` already carry the group context, use it to dedupe, and name no rule for `missing_group_key`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flag-rules-v2-local-evaluation`: **Group flags are evaluated for the group key** (new), **Closed parsing of config version 2 documents**, **Ordered evaluation of config version 2 flags**, **Local outcomes use the existing fallback paths**, **Dates are read in the project's timezone** and **Evidence for the harness capability**.
- `evaluate-flags`: **Snapshot unresolved flag reporting**.

## Impact

- Specs and one acceptance feature. No SDK code changes in this repository.
- An SDK that evaluates config version 2 flags locally adds group flags when it moves to contract 14.1.0. Until then its parser rejects them, so they fall back to the flags service as today, and it keeps its older harness version: the local evaluation suite of 14.1.0 runs the group corpus.
- The harness capability `feature_flags_local_evaluation_v2` does not change its name. It means the corpora of the contract version that the SDK follows.
