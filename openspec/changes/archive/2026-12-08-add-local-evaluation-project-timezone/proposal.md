## Why

The flags service reads a date without a UTC offset, and a relative date, in the project's timezone: config version 1 since [PostHog/posthog#65337](https://github.com/PostHog/posthog/pull/65337), and config version 2. The definitions feed does not carry that timezone, so local evaluation reads such dates in UTC. In a project that is not on UTC, a local result then differs from the remote one for a person whose date lies within the project's UTC offset of a boundary. In Europe/Oslo, `is_date_before "2024-03-31"` is false for `2024-03-30T23:30:00Z` on the flags service, and true when read in UTC. The SDK returns that wrong value with no fallback.

## What Changes

- The definitions feed names the project's timezone in an optional top-level `timezone`, the IANA name that the flags service evaluates with, in the legacy and the version 2 feed ([PostHog/posthog#145585](https://github.com/PostHog/posthog/pull/145585)). Contract 13.1.0 of the public rules v2 contract adds the field to the feed schema, and seven local cases with an unknown timezone ([posthog-sdk-test-harness#126](https://github.com/PostHog/posthog-sdk-test-harness/pull/126)).
- `flag-rules-v2-local-evaluation`: "Dates are read in UTC" becomes "Dates are read in the project's timezone". With a known timezone, dates without an offset and relative dates are read in it. Without one, a predicate that needs it cannot be decided (`missing_context`) and the flag falls back; dates with an offset, epoch seconds and a property that is not a date still decide. The feed loading, the evaluator inputs, the outcome table and the in-process replay follow.
- `flag-definition-loader`: a snapshot retains the feed's `timezone` as it retains the property matching version, and a shared cache keeps it in a top-level field of the same name. An unknown timezone never fails a load.
- `local-feature-flag-evaluator`: config version 1 dates use the feed's timezone as the effective timezone when the SDK knows it, and are unchanged otherwise.
- `evaluate-flags`: the unresolved reason `missing_context` also covers a config version 2 date that needs a timezone the SDK does not know.
- Acceptance: scenarios for a known Europe/Oslo timezone and an unknown one in `acceptance/private/flag-rules-v2-local-evaluation.feature`, and a new `acceptance/private/local-feature-flag-project-timezone.feature` for config version 1.

Config version 1 results change only where the feed names a timezone other than UTC, and then match the flags service. A config version 2 date predicate that needs a timezone falls back when the feed has none, where it was read in UTC.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `flag-rules-v2-local-evaluation`: dates in the project's timezone, and a fallback without it.
- `flag-definition-loader`: the project's timezone in snapshots and shared caches.
- `local-feature-flag-evaluator`: config version 1 dates use the project's timezone.
- `evaluate-flags`: `missing_context` covers an unknown project timezone.

## Impact

- posthog-sdk-test-harness: contract 13.1.0, released in [posthog-sdk-test-harness 1.43.0](https://github.com/PostHog/posthog-sdk-test-harness/releases/tag/1.43.0), and the local evaluation suite serves each case's timezone (#126). "Closed parsing of config version 2 documents" and the version rule of `local-feature-flag-evaluator` keep contract 13.0.0, because 13.1.0 changes neither the config schema nor the literal registry.
- sdk-specs: lands after [PostHog/sdk-specs#302](https://github.com/PostHog/sdk-specs/pull/302), which moves this capability to contract 13.0.0. "Ordered evaluation of config version 2 flags" and "Evidence for the harness capability" carry #302's text, so archiving this change keeps it.
- posthog-python: [PostHog/posthog-python#1328](https://github.com/PostHog/posthog-python/pull/1328) (config version 2) and [PostHog/posthog-python#1329](https://github.com/PostHog/posthog-python/pull/1329) (config version 1).
- posthog-node: [PostHog/posthog-js#5992](https://github.com/PostHog/posthog-js/pull/5992) (config version 2) and [PostHog/posthog-js#5993](https://github.com/PostHog/posthog-js/pull/5993) (config version 1).

## Out of scope

- SDKs other than posthog-python and posthog-node. Each reads the field on its own schedule; until then it keeps its current config version 1 results.
