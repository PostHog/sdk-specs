## Why

Flags with config version 2 ("flag rules v2") are built from ordered rules. Today SDKs never evaluate them locally: the definitions feed for local evaluation leaves them out, so a server SDK fetches each one from `/flags` on a single read and leaves it out of bulk and local-only reads.

The definitions endpoint is gaining a second feed, selected by `v=2`, that carries config version 1 and 2 flags side by side ([PostHog/posthog#135503](https://github.com/PostHog/posthog/pull/135503), [PostHog/posthog#135515](https://github.com/PostHog/posthog/pull/135515)). The public rules v2 contract already defines the config schema, the evaluation corpora and the hash vectors (`contracts/feature_flag_rules_v2` in posthog-sdk-test-harness). Contract 10.1.0 added what a local evaluator does with every corpus case, cases for inactive flags and for missing context, and a fixture of a whole mixed feed ([posthog-sdk-test-harness#111](https://github.com/PostHog/posthog-sdk-test-harness/pull/111)). Contract 10.2.0, released in [posthog-sdk-test-harness 1.37.0](https://github.com/PostHog/posthog-sdk-test-harness/releases/tag/1.37.0), adds two feed entries for outcomes this change decides ([posthog-sdk-test-harness#122](https://github.com/PostHog/posthog-sdk-test-harness/pull/122)). Contract 12.0.0, released in [posthog-sdk-test-harness 1.39.0](https://github.com/PostHog/posthog-sdk-test-harness/releases/tag/1.39.0), gives each predicate value the shape its operator reads ([posthog-sdk-test-harness#125](https://github.com/PostHog/posthog-sdk-test-harness/pull/125)). This change points at contract 12.0.0. Contract 12.1.0 ([posthog-sdk-test-harness#126](https://github.com/PostHog/posthog-sdk-test-harness/pull/126)) adds the project's timezone to the feed.

No spec says when an SDK may ask for the new feed, what it does with an entry it cannot read, or how a local result reaches the getters and the events. An SDK that gets this wrong returns a wrong value silently: today's evaluators read a config version 2 document as a flag with no conditions and return `false` as a local result, with no fallback.

`experiment-exposure` already requires that a locally evaluated split sends the same exposure with `locally_evaluated` true. Its acceptance scenarios for that carry a tag that no runner implements.

## What Changes

- A new capability, `flag-rules-v2-local-evaluation`:
  - Only an SDK that meets the whole capability, reads `/flags?v=4` records and sends the config version 2 events requests definitions with `v=2`. It does so on every definitions request, with no option. Every other SDK sends no `v`.
  - The feed is read like the legacy feed. A legacy body is a complete version 2 feed, and an unsupported entry never rejects the feed or another entry.
  - A closed parser reads each config version 2 document once. Anything the contract does not define makes the whole flag unsupported. Group, cohort and flag targeting are unsupported until the contract defines their evaluation.
  - Rules and their predicates are evaluated in stored order. The first predicate the SDK cannot decide ends the evaluation; it never skips to a later rule. The caller's property map is partial, so a key it did not supply cannot be decided, and for now neither can a key it lists as known absent.
  - Each outcome uses an existing path: a conclusive local record; for an undecided or unsupported flag, remote fallback in auto mode and an unresolved flag (`missing_context` or `unsupported_definition`) in local-only mode. Never `false`, the default value, or a later rule's value.
  - An inactive flag is a conclusive `null` with the reason code `flag_disabled`, whatever its document says. Legacy getters render it as `false`.
  - The local result is the record a `/flags?v=4` response carries, so getters, snapshots and both events treat it like a remote record, with `locally_evaluated` true.
  - Dates without an offset, and relative dates, are read in the project's timezone that the feed names. Without a known timezone, a predicate that needs one is `missing_context` and the flag falls back; dates with an offset and epoch seconds still decide.
  - The harness capability `feature_flags_local_evaluation_v2` is declared only in a release that requests `v=2`, after an in-process corpus replay and the black-box suite pass.
- `local-feature-flag-evaluator`: `filters.version` selects the evaluator on every path, the flag-dependency path included, and is read before `active`. A version other than absent, `1` or `2` is unsupported, active or not, and a config version 1 flag that depends on a flag of another version is inconclusive. Config version 1 dates use the feed's timezone when the SDK knows it, and are unchanged otherwise.
- `evaluate-flags`: an inactive flag of an unknown config version is unresolved with `unsupported_definition`, and a config version 2 flag never has the `experience_continuity` reason.
- `flag-definition-loader`: the shared definition cache keeps config version 1 entries in `flags` and every other entry in a new field, `flags_v2`, so an older SDK on the same cache never reads a config version 2 document. A snapshot retains the feed's `timezone`, and the cache keeps it in a field of the same name.
- Acceptance: a new `acceptance/private/flag-rules-v2-local-evaluation.feature` built on the contract's mixed-feed fixture and local cases, with a manual reload that sends a conditional request; the two local scenarios of `experiment-exposure.feature` rewritten with concrete definitions and moved to that feature, whose Background needs no fixture controls; shared-cache scenarios in `flag-definition-loader.feature`; and `local-feature-flag-project-timezone.feature` for config version 1 dates in the project's timezone.

No breaking change. Config version 1 flags, their evaluator and their events do not change, and an SDK that does not request `v=2` sees no difference.

## Capabilities

### New Capabilities

- `flag-rules-v2-local-evaluation`: when an SDK requests the version 2 definitions feed, how it parses and evaluates config version 2 flags, how each local outcome maps to the existing fallback paths, the local record and its events, dates, and the harness capability.

### Modified Capabilities

- `local-feature-flag-evaluator`: the config version selects the evaluator on every path, including flag dependencies; config version 1 dates use the project's timezone.
- `flag-definition-loader`: the `flags_v2` field of shared definition caches, and the project's timezone in snapshots and caches.
- `evaluate-flags`: an inactive flag of an unknown config version is unresolved.

## Impact

- Specs and acceptance features only. No SDK code changes in this repository.
- posthog-python is first: its config version 2 evaluator is a draft that nothing calls yet ([PostHog/posthog-python#1250](https://github.com/PostHog/posthog-python/pull/1250)). The dispatch on `filters.version` and the cache field follow, and the `v=2` request comes last, in its own release. posthog-node follows the same steps.
- posthog-sdk-test-harness binds the new steps and adds the black-box suite behind `feature_flags_local_evaluation_v2` ([posthog-sdk-test-harness#123](https://github.com/PostHog/posthog-sdk-test-harness/pull/123)): the mock serves a separate definitions document for `v=2` requests, with its own ETag, and records the query, and a local evaluation setup allows a remote fallback.
- No change to the `/flags` contract, the event schemas or the bootstrap format.

## Out of scope

- Group aggregation, cohort predicates and flag predicates in config version 2 documents. They stay unsupported locally until the contract adds their evaluation.
- The team setting `null_counts_as_not_set`, which local evaluation of neither config version reads yet.
- Typed flag accessors ([PostHog/sdk-specs#104](https://github.com/PostHog/sdk-specs/pull/104)). This change only says that a typed read of an inactive flag returns the caller's default.
- SDKs other than posthog-python and posthog-node; each ports the contract corpora on its own schedule.
