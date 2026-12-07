## Why

"Closed parsing of config version 2 documents" holds the parser to contract 12.0.0 of the public rules v2 contract, as released in posthog-sdk-test-harness 1.39.0, and says that this spec moves to a later major version only in a change of its own. This is that change. Contract 13.0.0, released in [posthog-sdk-test-harness 1.42.0](https://github.com/PostHog/posthog-sdk-test-harness/releases/tag/1.42.0) ([posthog-sdk-test-harness#128](https://github.com/PostHog/posthog-sdk-test-harness/pull/128)), accepts fewer documents:

- A boolean flag's `default_value` is `true` or `false`. A null default is malformed. With a null default, a legacy getter reads a no-match as `false` while a typed read returns the caller's default.
- The string value of `gt`, `gte`, `lt` and `lte` holds a finite decimal number: it matches the config schema's pattern and reads as a finite number (the semantic constraint `numeric_string_finite`). Before, a document with `gt "abc"` parsed, and the SDKs reported `missing_context` for a person who has the property. That reason tells the caller to fix the read, but the fix belongs in the flag.
- A `person` predicate with the operator `in`, `not_in` or `flag_evaluates_to`, or with a `group_type_index` that is not null, is malformed. This spec already marks such a document unsupported, because the flags service rejects it.

The SDK changes that follow contract 13.0.0 wait for this change.

## What Changes

- `flag-rules-v2-local-evaluation`:
  - "Closed parsing of config version 2 documents" accepts exactly the documents of contract 13.0.0. A string for `gt`, `gte`, `lt` and `lte` holds a finite decimal number, by the complete decimal grammar that config version 1 already uses for these operators, and a boolean document with a null `default_value` is unsupported. The paragraph on `person` predicates no longer says that the contract accepts them. The outline of predicate values gains five strings that are not finite decimal numbers, and a new scenario covers the null boolean default.
  - "Ordered evaluation of config version 2 flags" follows contract 13.0.0. A filter string that is not a finite decimal number makes the document unsupported, so the predicate is never left undecided with `missing_context`. `inf`, `infinity` and `nan` convert only in a supplied value.
  - "Evidence for the harness capability" replays the corpora, hash vectors and config fixtures of contract 13.0.0.
- `local-feature-flag-evaluator`: "The config version selects the evaluator" cites the version rule of contract 13.0.0. The rule itself (`config_versions`) did not change.
- `acceptance/private/flag-rules-v2-local-evaluation.feature` names contract 13.0.0 and harness 1.42.0. The mixed feed and the local cases that it copies did not change, and none of its documents has a null boolean default, a number string that is not a finite decimal number, or a `person` predicate that contract 13.0.0 rejects.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flag-rules-v2-local-evaluation`: **Closed parsing of config version 2 documents**, **Ordered evaluation of config version 2 flags** and **Evidence for the harness capability**.
- `local-feature-flag-evaluator`: **The config version selects the evaluator**.

## Impact

- Specs and one acceptance feature. No SDK code changes in this repository.
- The parser is stricter. A document with a null boolean default or a number string that is not a finite decimal number, which an SDK on contract 12.0.0 evaluated, is unsupported: the flag falls back to the flags service in auto mode and has no value in local-only mode. The flags service's version 2 parser follows contract 13.0.0 ([PostHog/posthog#148114](https://github.com/PostHog/posthog/pull/148114)), and so does PostHog's config validator ([PostHog/posthog#148113](https://github.com/PostHog/posthog/pull/148113)).
- The replay of "Evidence for the harness capability" changes with the contract: 52 `invalid` config fixtures (45 in contract 12.0.0), 14 boolean `parser` cases (9), and across the four corpora 222 `conclusive` cases (226) and 41 `unsupported_definition` cases (36). The boolean and experiment cases that expected a null boolean value are removed or replaced by `*_false_default` cases. No spec or acceptance feature cites a removed case.
- posthog-python ([PostHog/posthog-python#1356](https://github.com/PostHog/posthog-python/pull/1356)) and posthog-node ([PostHog/posthog-js#6097](https://github.com/PostHog/posthog-js/pull/6097)) vendor contract 13.0.0 and follow this change. They merge after it.
