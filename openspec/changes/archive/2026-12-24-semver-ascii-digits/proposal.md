## Why

"Semantic-version criteria use consistent normalization and range matching" says core components are unsigned 64-bit integers, but never says which digits spell one. SemVer identifiers are ASCII digits only, and so is the flags service's parser. Host runtimes disagree: a JavaScript `/^\d+$/` test is ASCII-only, while Python's `str.isdigit()` and `int()` both accept every Unicode decimal digit. The spec's own numeric-comparison requirement already pins `gt`, `gte`, `lt`, and `lte` to "ASCII decimal digits"; the semantic-version requirement was silent.

Read with a Unicode-wide digit test, a person property such as `"١٢.0.0"` (Arabic-Indic) or `"１２.0.0"` (fullwidth) parses as `12.0.0` and a `semver_*` filter matches it locally, while the service does not match it. PostHog/posthog-python#1414 fixed that by narrowing `_semver_numeric_identifier` to ASCII, after diffing a table of property/filter pairs against posthog-node. The fix went to the one place every `semver_*` operator and the tilde/caret/wildcard bounds pass through.

## What Changes

- **"Semantic-version criteria use consistent normalization and range matching"**: core components, the numeric identifiers of a prerelease or build suffix, and the numeric components of a tilde, caret, or wildcard range SHALL be written with ASCII decimal digits only. Any other Unicode decimal digit makes that version or range invalid instead of being read as its numeric value, and the existing rules for an invalid property version (definitive no-match) and an invalid condition version or range (inconclusive) then apply. Implementations SHALL NOT use a digit test or integer conversion whose accepted alphabet is wider than ASCII.
- Three rows added to the direct-comparison scenario.

This states the behavior posthog-node and the flags service already have; only an SDK on a runtime with Unicode-wide digit handling changes.

## Needs human review

posthog-python#1414's repro expects `match_property` to raise `InconclusiveMatchError` for a non-ASCII-digit **property** value, while this spec makes an invalid property version a definitive no-match for every semantic-version operator, including `semver_neq`. If posthog-python treats invalid property versions as inconclusive generally, that is a separate, pre-existing divergence from the requirement's last paragraph rather than something this change introduces. It is worth checking against the SDK, and this change deliberately does not alter that paragraph.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `local-feature-flag-evaluator`: modifies "Semantic-version criteria use consistent normalization and range matching".

## Impact

- posthog-python: PostHog/posthog-python#1414 conforms.
- posthog-node: already conforms (`/^\d+$/`).
- Other server SDKs with local semantic-version evaluation (posthog-ruby, posthog-php, posthog-go, posthog-java, posthog-dotnet, posthog-elixir, posthog-rs): conform where their numeric parsing is ASCII-only, which is the default on most of these runtimes.
- Acceptance: three example rows added to the direct-comparison scenario in `acceptance/private/local-feature-flag-evaluator.feature`; no new steps.
