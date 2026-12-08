## RENAMED Requirements

- FROM: `### Requirement: Dates are read in UTC`
- TO: `### Requirement: Dates are read in the project's timezone`

## MODIFIED Requirements

### Requirement: Loading the version 2 feed

The SDK SHALL read the version 2 feed as it reads the legacy feed: `flags`, `group_type_mapping`, `cohorts`, and the optional `minimal_flag_called_events`, `property_matching_version` and `timezone` (see "Dates are read in the project's timezone"). The `flags` list holds config version 1 entries, exactly as the legacy feed carries them, and config version 2 entries, inactive ones included. For a project without config version 2 flags, the flags service answers `v=2` with the legacy body and its ETag. The SDK SHALL load that body as a complete version 2 feed, and its results SHALL NOT change.

The flags service also answers `v=2` with the legacy body and its ETag while a project's version 2 entry is missing or cannot be read, for a project with config version 2 flags too. The SDK loads that body the same way. The project's config version 2 flags then have no local definition until a later response carries them, as for a key the feed leaves out.

The SDK does not read the optional team setting `null_counts_as_not_set` yet, as config version 1 local evaluation does not read it today. It ignores the field like any other unknown top-level field, and a JSON `null` that the caller supplies is a present value: `is_set` matches it and `is_not_set` does not. A later change specifies the setting for both config versions together.

The SDK SHALL load every entry it can read. It SHALL NOT reject the feed, or another entry, because one entry is unsupported. It SHALL ignore top-level fields, and entry fields outside `filters`, that it does not know. The entry fields that describe the row, such as `evaluation_runtime` and `evaluation_contexts`, mean for a config version 2 entry what they mean for a config version 1 entry. `ensure_experience_continuity` and `bucketing_identifier` do not apply to a config version 2 entry (see "Ordered evaluation of config version 2 flags").

#### Scenario: A legacy body is a complete version 2 feed (@server)
- **GIVEN** a project has only config version 1 flags, and the flags service answers `v=2` with the legacy body
- **WHEN** the SDK loads the body and evaluates the config version 1 flag "legacy-banner"
- **THEN** the result is the result the SDK returned before it requested `v=2`
- **AND** no remote evaluation request is sent

#### Scenario: Config version 1 and 2 entries load side by side (@server)
- **GIVEN** the feed holds the config version 1 flag "legacy-banner" and the config version 2 flag "layout-preview"
- **WHEN** both flags are read locally
- **THEN** the config version 1 evaluator decides "legacy-banner" and the config version 2 evaluator decides "layout-preview"
- **AND** no remote evaluation request is sent

#### Scenario: An unknown entry field outside filters is ignored (@server)
- **GIVEN** a config version 2 entry carries an entry field that this SDK does not know, outside `filters`
- **WHEN** the feed is loaded and the flag is read
- **THEN** the flag is evaluated as if the field were absent

### Requirement: Ordered evaluation of config version 2 flags

The SDK SHALL evaluate a parsed config version 2 flag as contract 13.1.0 of the public rules v2 contract defines. Its result SHALL equal the expected value, reason code, rule and variant of every case of the contract's evaluation corpora that the contract's local outcome table (`rules/local_outcomes.json`) marks `conclusive`, and it SHALL return no value for every case that the table marks `inconclusive`.

Rules are tried in stored order, and the predicates of a rule are checked in stored order. The first predicate that does not match ends that rule, and evaluation moves on to the next rule. The first predicate that the SDK cannot decide ends the whole evaluation as inconclusive. The SDK SHALL NOT skip a rule it cannot decide to try a later rule, because an earlier rule that matches is terminal.

The SDK SHALL evaluate with these inputs:

- the identifier: the distinct ID, as a string. The SDK SHALL ignore the entry's `ensure_experience_continuity` and `bucketing_identifier`, as the flags service does for a config version 2 flag: experience continuity never leaves such a flag unresolved, and a device ID never replaces the distinct ID;
- the person properties that the caller supplied, as a partial map, with the property `distinct_id` set to the distinct ID when the caller did not supply that key. The flags service and config version 1 local evaluation add it the same way, so a predicate on `distinct_id` is decided locally. A key that the caller did not supply is unknown, not absent, so no predicate on it can be decided, including `is_not_set`. In an SDK that accepts the known-absence input of `local-feature-flag-evaluator`, a key that the caller lists as known absent cannot be decided either, and the SDK SHALL NOT read a value that the caller also supplied for it. The remote fallback carries the listing, as "Remote fallback carries known-absent keys" in `local-feature-flag-evaluator` defines;
- explicit exact matching when the definitions snapshot's `property_matching_version` is `2`, as "Definition snapshots retain the property matching version" in `flag-definition-loader` defines;
- the project's timezone when the SDK knows it, and no timezone otherwise (see "Dates are read in the project's timezone").

A predicate also cannot be decided when the supplied value is one that the contract's cases mark `invalid_property`, such as `null` for `gt`, or when the SDK cannot reproduce how the flags service reads a value that the contract does not pin, for example a date format that the contract does not list. The SDK SHALL NOT treat such a predicate as a match or as a miss. A supplied value whose result the contract pins keeps that result: a string that is neither a date nor a number, for a date operator, or not a version, for a semantic-version operator, is a miss (`v2_boolean.property.date_bad_subject`, `v2_boolean.property.semver_bad_subject`).

Contract 13.1.0 leaves how an operator compares a supplied value with its filter value to the existing property language, which these requirements of `local-feature-flag-evaluator` define: "Backend-compatible property-filter stringification", "Backend boolean gate and Unicode-lowercase exact property filters", "ASCII-lowercase string search property filters", "Multi-contains string search uses ANY semantics", "Numeric criteria use complete finite binary64 comparisons", "Date criteria compare normalized instants in the effective timezone" and "Semantic-version criteria use consistent normalization and range matching". The SDK SHALL compare the values of a config version 2 predicate as they define, and SHALL NOT throw for a predicate, as "Property matching criteria use a canonical operator inventory and result model" requires. Where those requirements differ from this capability or from contract 13.1.0, this capability and the contract win. The main differences are:

- A filter value is one that "Closed parsing of config version 2 documents" accepts. Any other, such as a missing value for an operator that reads one, or a string for `gt`, `gte`, `lt` or `lte` that does not hold a finite decimal number, makes the document unsupported, and `gt`, `gte`, `lt` and `lte` also take a JSON number.
- A key that the caller did not supply, or lists as known absent, cannot be decided, as the inputs above say. The known-absent results of those requirements do not apply.
- For `gt`, `gte`, `lt` and `lte`, a supplied string converts to a number as the range operators of the numeric requirement convert one, so `inf`, `infinity` and `nan` in any letter case convert too. A supplied value that does not convert is `invalid_property`, which cannot be decided, instead of a miss.
- Dates are read in the timezone of the inputs above, not in the effective timezone of the date requirement. A numeric property, or a string that converts to a number as the bullet above says, is Unix epoch seconds, fractional ones included, except that a negative one is rounded down to a whole second. A wall-clock time that a spring-forward transition skips is a miss, as the contract defines. An epoch that is not finite, or that is outside the years 1 to 9999 in UTC, cannot be decided.
- `regex` and `not_regex` follow the next paragraph.

`regex` and `not_regex` SHALL follow "Regular-expression criteria perform safe case-sensitive search" in `local-feature-flag-evaluator`, because the contract's shared cases do not define the regular-expression dialect or an execution budget: a case-sensitive search of the value's text, an end anchor `$` that does not match before a trailing line feed, and the portable subset outside which the SDK defers the criterion instead of returning its engine's result. Config version 2 differs from that requirement in two ways: a pattern that is not valid ends the evaluation with `invalid_regex` when evaluation reaches the predicate, instead of a miss; and the known-absent rule of that requirement does not apply, because a key listed as known absent cannot be decided here. An invalid pattern, a pattern or a value outside the portable subset, and a regular expression that fails to execute each end the evaluation with the reason `unsupported_definition`. The SDK SHALL NOT throw for any of them, and neither `not_regex` nor the predicate's `negation` turns one into a match.

#### Scenario: A rule that matches before a missing property decides the flag (@server)
- **GIVEN** the string flag "example-display-key" has three rules in this order: "plan" is "pro" returns "first"; "color" is "blue" returns "second"; everyone returns "third"
- **WHEN** it is read locally with person properties `{"plan": "pro"}`
- **THEN** the result is "first" with the reason code `targeting_match` and the first rule
- **AND** no remote evaluation request is sent

#### Scenario: A missing property ends the evaluation (@server)
- **GIVEN** the same flag "example-display-key"
- **WHEN** it is read locally with person properties `{"plan": "free"}`
- **THEN** local evaluation is inconclusive with the reason `missing_context`
- **AND** the third rule's value "third" is not returned as a local result

#### Scenario: is_not_set on a key the caller did not supply cannot be decided (@server)
- **GIVEN** the boolean flag "beta-opt-in" has one rule that targets persons whose "opted_out" property `is_not_set`
- **WHEN** it is read locally with person properties `{"plan": "pro"}`
- **THEN** local evaluation is inconclusive with the reason `missing_context`

#### Scenario: A key listed as known absent is not decided locally (@server)
- **GIVEN** the same flag "beta-opt-in", in an SDK that accepts known-absent property keys
- **WHEN** it is read with person properties `{"opted_out": true}` and person property key "opted_out" listed as known absent
- **THEN** local evaluation is inconclusive with the reason `missing_context`
- **AND** the remote fallback request carries `person_property_keys_known_absent` equal to `["opted_out"]`

### Requirement: Local outcomes use the existing fallback paths

Each local outcome of a config version 2 flag SHALL use a path that the SDK already has for config version 1 flags:

| Local outcome | Auto mode | Local-only mode | Unresolved reason |
| --- | --- | --- | --- |
| Conclusive | The local record. No remote evaluation request for this flag. | The local record. | none |
| A predicate cannot be decided: a missing property, a key listed as known absent, a date that needs a timezone the SDK does not know, or a supplied value that "Ordered evaluation of config version 2 flags" leaves undecided | Remote fallback for this flag | No value: the flag is unresolved | `missing_context` |
| Unsupported document, or an invalid regular expression | Remote fallback for this flag | No value: the flag is unresolved | `unsupported_definition` |
| Inactive flag | The `flag_disabled` record of "Inactive config version 2 flags" | The same record | none |

The SDK SHALL NOT turn an inconclusive or unsupported outcome into `false`, the flag's `default_value`, an empty string, an empty object, or the value of a later rule. A failed remote fallback follows the existing rules for a failed remote evaluation, and the SDK SHALL NOT replace it with a local value.

A single read falls back for its own flag. A bulk read and an evaluated snapshot use the single fallback request that `evaluate-flags` and `get-feature-flags` already define, and keep every locally resolved record. "Snapshot unresolved flag reporting" in `evaluate-flags` applies, as this change amends it for an inactive flag of an unknown config version and for experience continuity. "Warning for flags local evaluation never resolves" in `evaluate-flags` also applies, with its `evaluation_runtime` exclusion: when definitions load, an active config version 2 entry whose document is unsupported, and an entry of an unknown config version, active or not, warn with `unsupported_definition`. An inactive config version 2 entry never warns. The reason reported is the cause that ended the evaluation. The document is parsed before any rule is evaluated, so an unsupported document reports `unsupported_definition` whatever the context.

#### Scenario: An unsupported flag falls back on its own in auto mode (@server)
- **GIVEN** the feed holds the supported config version 2 flag "layout-preview" and the unsupported flag "future-rule-type"
- **AND** the flags service returns `false` for "future-rule-type"
- **WHEN** "future-rule-type" is read for distinct id "person-example"
- **THEN** the read returns `false` from the remote response
- **AND** one remote evaluation request is sent
- **WHEN** "layout-preview" is read for distinct id "person-example" with person properties `{"plan": "pro"}`
- **THEN** the read returns `true` with no further remote evaluation request

#### Scenario: In local-only mode an undecided flag has no value (@server)
- **GIVEN** the feed holds the supported flag "layout-preview" and the unsupported flags "future-config-version", "future-rule-type" and "future-rule-field"
- **WHEN** flags are evaluated for distinct id "person-example" with person properties `{"plan": "pro"}` and local-only evaluation enabled
- **THEN** the snapshot has "layout-preview" with the value `true`
- **AND** the snapshot has no value for the three unsupported flags, and reports each as unresolved with the reason `unsupported_definition` where the SDK exposes unresolved flags
- **AND** no remote evaluation request is sent

#### Scenario: A bulk read falls back once and keeps the local records (@server)
- **GIVEN** the feed holds the supported flags "layout-preview" and "checkout-copy" and the unsupported flag "future-rule-type"
- **AND** the flags service returns `false` for "layout-preview" and `false` for "future-rule-type"
- **WHEN** flags are evaluated for distinct id "person-example" with person properties `{"plan": "pro"}`
- **THEN** one remote evaluation request is sent
- **AND** the snapshot has "layout-preview" `true` and "checkout-copy" "short" from local evaluation, and "future-rule-type" `false` from the remote response

#### Scenario: A failed fallback is not turned into a local value (@server)
- **GIVEN** local evaluation of the config version 2 flag "example-display-key" is inconclusive with the reason `missing_context`
- **AND** the remote fallback fails
- **WHEN** the flag is read
- **THEN** the read reports no value, as for a failed remote evaluation of a config version 1 flag
- **AND** it does not return "third", `false` or the flag's default value

### Requirement: Dates are read in the project's timezone

The config version 2 evaluator SHALL read a date, or a date and time, without an offset, in a filter value and in a property value, and a relative date, in the project's timezone when the SDK knows it, as "Definition snapshots retain the project's timezone" in `flag-definition-loader` defines. The flags service reads such dates in the project's timezone, and counts a relative date back from the current time on the wall clock of that timezone.

- With a known timezone, the SDK SHALL pass it to the config version 2 evaluator, which reads dates without an offset and relative dates in it, as contract 13.1.0 of the public rules v2 contract defines (`v2_boolean.property.timezone`, `v2_boolean.property.wall_clock_no_offset` and the `relative_dst` cases).
- With an unknown timezone, the SDK SHALL pass no timezone. A predicate that compares a date without an offset, in its filter value or in the supplied property value, or a relative date, cannot be decided: the evaluation ends there as inconclusive with the reason `missing_context`, as "Local outcomes use the existing fallback paths" defines.
- The evaluator SHALL read the supplied property value before it asks for the timezone, as the flags service does. A property value that is not a date is a no-match in every timezone, so the predicate decides without one.

A value with `Z` or an offset denotes that instant, and Unix epoch seconds denote theirs, with or without a timezone. The local corpus of contract 13.1.0 pins these outcomes with its `unknown_timezone` cases. The SDK SHALL NOT use the host's timezone. The only exception is the in-process replay of "Evidence for the harness capability", which passes each case's own timezone.

Why: a date read in the wrong timezone gives a wrong value with no fallback. Without the timezone the SDK cannot tell a right reading from a wrong one, so it asks the flags service, which can.

#### Scenario Outline: A filter date without an offset is midnight in the project's timezone (@server)
- **GIVEN** the definitions feed names the timezone "Europe/Oslo"
- **AND** the boolean flag "launch-window" has one rule that targets persons whose "signed_up_at" `is_date_before` "2024-03-31"
- **WHEN** it is read locally with person property "signed_up_at" equal to <signed_up_at>
- **THEN** the result is <result>, because midnight on March 31 in Oslo is "2024-03-30T23:00:00Z"
- **AND** no remote evaluation request is sent

  | signed_up_at | result |
  | "2024-03-30T22:30:00Z" | `true` |
  | "2024-03-30T23:30:00Z" | `false`; read in UTC it would be `true` |

#### Scenario: A relative date counts back on the wall clock of the project's timezone (@server)
- **GIVEN** the SDK clock is fixed at "2024-03-31T12:00:00Z", which is 14:00 in Oslo after the clocks changed that night
- **AND** the definitions feed names the timezone "Europe/Oslo"
- **AND** the boolean flag "recent-signup" has one rule that targets persons whose "signed_up_at" `is_date_after` "-1d"
- **WHEN** it is read locally with person property "signed_up_at" equal to "2024-03-30T12:30:00Z"
- **THEN** the result is `false`, because one day before is 14:00 on March 30 in Oslo, "2024-03-30T13:00:00Z"

#### Scenario Outline: Without a known timezone a date that needs one is not decided locally (@server)
- **GIVEN** the definitions feed has <timezone>
- **AND** the boolean flag "launch-window" has one rule that targets persons whose "signed_up_at" <predicate>
- **WHEN** it is read locally with person property "signed_up_at" equal to <signed_up_at>
- **THEN** local evaluation is inconclusive with the reason `missing_context`
- **AND** the other flags of the feed load and evaluate as before

  | timezone | predicate | signed_up_at |
  | no `timezone` | `is_date_before` "2024-03-31" | "2024-03-30T23:30:00Z" |
  | `timezone` `null` | `is_date_before` "2024-03-31T00:00:00Z" | "2024-03-31T00:30:00" |
  | `timezone` "" | `is_date_after` "-1d" | "2024-03-30T12:30:00Z" |
  | `timezone` "Mars/Olympus_Mons", which the runtime cannot resolve | `is_date_before` "2024-03-31" | "2024-03-30T23:30:00Z" |

#### Scenario Outline: Without a known timezone dates with an offset, and a property that is not a date, still decide (@server)
- **GIVEN** the definitions feed has no `timezone`
- **AND** the boolean flag "launch-window" has one rule that targets persons whose "signed_up_at" <predicate>
- **WHEN** it is read locally with person property "signed_up_at" equal to <signed_up_at>
- **THEN** the result is `true`
- **AND** no remote evaluation request is sent

  | predicate | signed_up_at |
  | `is_date_after` "2024-03-31T00:00:00+01:00" | "2024-03-30T23:30:00Z" |
  | `is_date_before` "2024-03-31T00:00:00Z" | `1711841400` |
  | not `is_date_before` "2024-03-31" | "not-a-date", a no-match for `is_date_before` in every timezone |

### Requirement: Evidence for the harness capability

An SDK SHALL replay in process, through its config version 2 evaluator, every case of the boolean, value, experiment and local evaluation corpora and the hash vectors of contract 13.1.0, and SHALL check each case against the local outcome that `rules/local_outcomes.json` gives it. The replay evaluates each case with its own context, through a private test seam where the public API cannot pass it: a complete property map, the case's current time and timezone (no timezone when it is `null`), and the hash that a white-box hash case fixes. The SDK SHALL also replay in process, through its config version 2 parser, every config fixture of contract 13.1.0 that `manifest.json` lists under `fixtures/config/`: every `invalid` fixture is unsupported, every `valid` fixture with only person targeting parses, and a `valid` fixture that aggregates by group (`string_group_assignment`, `group_all_rule_types`) is unsupported locally, as "Closed parsing of config version 2 documents" requires. Some parser rules of the contract, such as an empty `exact` list or an object value, have a config fixture and no corpus case. The SDK SHALL declare the harness capability `feature_flags_local_evaluation_v2` only in a release that requests `v=2`, and only when both replays and the harness's black-box local evaluation suite pass.

#### Scenario: The capability is declared with the version 2 request (@server)
- **GIVEN** an SDK release that evaluates config version 2 flags but does not yet request `v=2`
- **WHEN** its harness adapter reports its capabilities
- **THEN** it does not declare `feature_flags_local_evaluation_v2`
