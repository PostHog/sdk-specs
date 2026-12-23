# Flag Rules V2 Local Evaluation Specification

## Purpose

`flag-rules-v2-local-evaluation` is how a server SDK evaluates feature flags with config version 2 ("flag rules v2") from local definitions, as the public rules v2 contract in posthog-sdk-test-harness (`contracts/feature_flag_rules_v2`) defines them.

It covers:

- when an SDK requests the definitions feed with `v=2`, and how it reads that feed
- the closed parser that reads each config version 2 document once
- ordered evaluation of rules and predicates against a partial property map
- how a conclusive, undecided or unsupported result reaches the getters, snapshots, remote fallback and events
- the harness capability `feature_flags_local_evaluation_v2`

`local-feature-flag-evaluator` keeps config version 1 flags and selects between the two evaluators by `filters.version`. `flag-definition-loader` keeps the definition cache, whose field `flags_v2` holds the config version 2 entries.

## Applicability

`server` — server SDKs that poll flag definitions and evaluate locally. An SDK that does not implement this capability never requests `v=2` and never reads `flags_v2`, so it sees no config version 2 flag in its definitions.
## Requirements
### Requirement: Requesting the version 2 definitions feed

A server SDK SHALL request local-evaluation definitions with the query parameter `v=2` only when it meets every requirement of this capability, reads `/flags?v=4` records, sends the config version 2 attribution on `$feature_flag_called` (`feature-flag-called-tracker`), and sends `$experiment_exposure` (`experiment-exposure`). Such an SDK SHALL send exactly one `v` parameter, with the value `2`, on every definitions request: the first load, each poll, a manual reload, and a conditional request that carries an ETag. It SHALL keep every other parameter and header of the request as it is, and SHALL NOT offer an option that sends another value or none. An SDK that does not meet these requirements SHALL NOT send a `v` parameter on a definitions request.

The flags service answers exactly `v=2` with the version 2 feed, or with the legacy body in the cases that "Loading the version 2 feed" names. It answers every other value, a repeated `v` and no `v` with the legacy feed, which leaves config version 2 flags out. A server that does not know the parameter ignores it and answers with the legacy feed. The ETag of a `v=2` response is the validator for the next `v=2` request.

Why: an SDK without a config version 2 evaluator reads a config version 2 document as a config version 1 flag with no conditions. It returns `false` as a local result, with no remote fallback. Leaving config version 2 flags out of the legacy feed is what protects those SDKs, so only an SDK that can evaluate the flags may ask for them.

#### Scenario: Every definitions request asks for the version 2 feed (@server)
- **GIVEN** a server SDK with this capability and local evaluation enabled
- **WHEN** it loads definitions, polls them again, and reloads them manually
- **THEN** each definitions request carries exactly one `v` parameter, equal to `2`
- **AND** a request that follows a `200` response with an ETag sends that ETag, as before

#### Scenario: An SDK without the config version 2 evaluator does not ask for the feed (@server)
- **GIVEN** a server SDK that does not evaluate config version 2 flags locally
- **WHEN** it loads definitions
- **THEN** the definitions request carries no `v` parameter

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

### Requirement: Closed parsing of config version 2 documents

The SDK SHALL read each config version 2 `filters` document with a closed parser. It SHOULD parse a document once, when it loads the definitions, and evaluate the parsed form on each read. The parser SHALL accept exactly the documents that contract 14.1.0 of the public rules v2 contract in posthog-sdk-test-harness accepts: `contracts/feature_flag_rules_v2/schemas/config.schema.json`, its literal registry and its semantic constraints. A later major version of the contract can change that set, and this spec moves to it only in a change of its own. It SHALL mark every other document unsupported, including a document with an unknown return type, rule type, property type, operator, `on_rollout_miss` policy, assignment target or assignment algorithm; a field that a closed object does not define; a missing required field; or a value of the wrong JSON type or outside its range. The parser SHALL ignore the presentation fields that the contract allows and evaluators do not read: a rule's `description` and `metadata`, and a predicate's `label`.

The parser SHALL accept the `value` of a `person` or `group` predicate only in the shape its operator reads, as the config schema of contract 14.1.0 defines it. A predicate without an operator, or with a null operator, reads as `exact`.

| Operator | Value |
| --- | --- |
| `exact`, `is_not` | a string, a boolean, or a non-empty list of strings and booleans |
| `icontains`, `not_icontains`, `starts_with`, `not_starts_with`, `ends_with`, `not_ends_with`, `regex`, `not_regex`, `semver_*`, `is_date_*` | a string |
| `icontains_multi`, `not_icontains_multi` | a list of strings |
| `gt`, `gte`, `lt`, `lte` | a number, or a string that holds a finite decimal number |

A null or missing `value` is invalid for every operator in the table. Any other shape, such as a number for `exact`, a nested list or an object, makes the document unsupported. `is_set` and `is_not_set` ignore the value.

A string holds a finite decimal number when the whole string matches the config schema's pattern `^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$`, the complete decimal grammar of "Numeric criteria use complete finite binary64 comparisons" in `local-feature-flag-evaluator`, and the number it reads as is finite in binary64, as the semantic constraint `numeric_string_finite` requires. So `"+5"`, `".5"`, `"5."` and `"07"` are numbers, and `"abc"`, `"Infinity"`, `"1e999"`, `" 7"` and `"7\n"` make the document unsupported.

The parser SHALL accept only `true` or `false` as the `default_value` of a boolean flag, so a boolean document with a null `default_value` is unsupported. A null `default_value` stays valid for a string, number or object flag.

A flag's holdout is the optional field `holdout` of the document. A document with a null `holdout`, or with a `holdout` on a rule, is unsupported.

A document with an `aggregation_group_type_index`, which can be `0`, is a group flag (see "Group flags are evaluated for the group key"). Every other document is a person flag. The config schema accepts some documents that the contract does not evaluate, and the SDK SHALL mark these unsupported too:

- a document with a predicate of type `cohort` or `flag`;
- a person flag with a predicate of type `group`;
- a group flag with a predicate of type `person`, or with a `group` predicate whose `group_type_index` is missing or is not the flag's `aggregation_group_type_index`. The SDK SHALL NOT infer a missing index;
- a document with a `group` predicate whose operator is `in`, `not_in` or `flag_evaluates_to`.

Such a flag falls back to the flags service. The SDK SHALL also mark unsupported a document with a `person` predicate whose operator is `in`, `not_in` or `flag_evaluates_to`, or whose `group_type_index` is not null. The contract's config schema rejects these, as the flags service does: those operators belong to cohort and flag predicates and a person predicate reads no group.

An unsupported document makes the whole flag unsupported. The SDK SHALL NOT evaluate any rule of it, including a rule that comes before the unsupported part. Other entries of the feed are not affected.

Why: a document written for a newer contract can change the meaning of the rules the parser does recognise. A parser that evaluates what it recognises and skips the rest returns a value that the flags service would not. The flags service compares the value of a text operator by its JSON text, so `7` matches the property `"7"` and `7.0` does not. A reader that parses both to the same number cannot tell which one the service compares, so the contract requires a string there. A group flag gives everyone in a group the same result, and a predicate on anything but that group could break this.

#### Scenario: An unknown rule type in a later rule makes the whole flag unsupported (@server)
- **GIVEN** the config version 2 flag "future-rule-type" has a first rule that targets everyone with the value `true`, and a second rule of rule type "scheduled_release"
- **WHEN** "future-rule-type" is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the first rule's value is not returned as a local result

#### Scenario: An unknown field in a later rule makes the whole flag unsupported (@server)
- **GIVEN** the config version 2 flag "future-rule-field" has a first rule that targets everyone with the value "compact", and a second rule that carries the field "schedule"
- **WHEN** "future-rule-field" is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`

#### Scenario Outline: A predicate that the flag may not have makes the whole flag unsupported (@server)
- **GIVEN** <flag> whose first rule targets everyone, and whose second rule has <predicate>
- **WHEN** the flag is read locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the first rule's value is not returned as a local result

  | flag | predicate |
  | a person flag | a predicate of type `group` |
  | a person flag | a predicate of type `cohort` |
  | a person flag | a predicate of type `flag` |
  | a group flag with `aggregation_group_type_index` 0 | a predicate of type `person` |
  | a group flag with `aggregation_group_type_index` 0 | a `group` predicate with `group_type_index` 1 |
  | a group flag with `aggregation_group_type_index` 0 | a `group` predicate without a `group_type_index` |
  | a group flag with `aggregation_group_type_index` 0 | a `group` predicate with `group_type_index` 0 and the operator `in` |

#### Scenario Outline: A predicate value that its operator cannot read makes the whole flag unsupported (@server)
- **GIVEN** a config version 2 flag whose first rule targets everyone with the value `true`, and whose second rule has the person predicate <predicate>
- **WHEN** the flag is read locally for distinct id "person-example" with the person property `plan` "pro"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the first rule's value is not returned as a local result

  | predicate |
  | `plan` `exact` `7` |
  | `plan` `exact` `["pro", 7]` |
  | `plan` without an operator, value `7` |
  | `plan` `exact` `["pro", ["7"]]` |
  | `plan` `is_not` `null` |
  | `plan` `icontains` `true` |
  | `plan` `gt` `true` |
  | `plan` `gt` `"abc"` |
  | `plan` `lt` `"Infinity"` |
  | `plan` `lt` `"1e999"` |
  | `plan` `gt` `" 7"` |
  | `plan` `gt` `"7\n"` |

#### Scenario: A boolean flag with a null default value is unsupported (@server)
- **GIVEN** a boolean config version 2 flag whose `default_value` is `null`, and whose only rule targets everyone with the value `true`
- **WHEN** the flag is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the rule's value is not returned as a local result

#### Scenario: A holdout on a rule makes the whole flag unsupported (@server)
- **GIVEN** a config version 2 flag whose first rule targets everyone with the value "first", and whose second rule is an experiment with a `holdout`
- **WHEN** the flag is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the first rule's value is not returned as a local result

#### Scenario: Open objects do not make a document unsupported (@server)
- **GIVEN** the config version 2 flag "layout-preview" has a rule with a `description`, rule `metadata` `{"display_color": "blue"}` and a predicate `label`
- **WHEN** "layout-preview" is read locally
- **THEN** it is evaluated, and the `description`, `metadata` and `label` do not change the result

### Requirement: Ordered evaluation of config version 2 flags

The SDK SHALL evaluate a parsed config version 2 flag as contract 14.1.0 of the public rules v2 contract defines. Its result SHALL equal the expected value, reason code, rule and variant of every case of the contract's evaluation corpora that the contract's local outcome table (`rules/local_outcomes.json`) marks `conclusive`, and it SHALL return no value for every case that the table marks `inconclusive`.

The SDK SHALL check the flag's holdout before it reads any rule. The result of a held-out person or group is the flag's `default_value` with the reason code `holdout`, and names no rule and no variant. It does not depend on the rules: it is the same before a targeted release, before a paused experiment, for a flag without rules, and before a rule whose predicate the SDK cannot decide. An empty identifier is never held out.

Rules are tried in stored order, and the predicates of a rule are checked in stored order. The first predicate that does not match ends that rule, and evaluation moves on to the next rule. The first predicate that the SDK cannot decide ends the whole evaluation as inconclusive. The SDK SHALL NOT skip a rule it cannot decide to try a later rule, because an earlier rule that matches is terminal.

The SDK SHALL evaluate with these inputs:

- the identifier: the distinct ID, as a string, or the group key of a group flag, as "Group flags are evaluated for the group key" defines. The SDK SHALL ignore the entry's `ensure_experience_continuity` and `bucketing_identifier`, as the flags service does for a config version 2 flag: experience continuity never leaves such a flag unresolved, and a device ID never replaces the distinct ID;
- the person properties that the caller supplied, as a partial map, with the property `distinct_id` set to the distinct ID when the caller did not supply that key. The flags service and config version 1 local evaluation add it the same way, so a predicate on `distinct_id` is decided locally. A key that the caller did not supply is unknown, not absent, so no predicate on it can be decided, including `is_not_set`. In an SDK that accepts the known-absence input of `local-feature-flag-evaluator`, a key that the caller lists as known absent cannot be decided either, and the SDK SHALL NOT read a value that the caller also supplied for it. The remote fallback carries the listing, as "Remote fallback carries known-absent keys" in `local-feature-flag-evaluator` defines;
- for a group flag, the group's properties in place of the person properties, as "Group flags are evaluated for the group key" defines;
- explicit exact matching when the definitions snapshot's `property_matching_version` is `2`, as "Definition snapshots retain the property matching version" in `flag-definition-loader` defines;
- the project's timezone when the SDK knows it, and no timezone otherwise (see "Dates are read in the project's timezone").

A predicate also cannot be decided when the supplied value is one that the contract's cases mark `invalid_property`, such as `null` for `gt`, or when the SDK cannot reproduce how the flags service reads a value that the contract does not pin, for example a date format that the contract does not list. The SDK SHALL NOT treat such a predicate as a match or as a miss. A supplied value whose result the contract pins keeps that result: a string that is neither a date nor a number, for a date operator, or not a version, for a semantic-version operator, is a miss (`v2_boolean.property.date_bad_subject`, `v2_boolean.property.semver_bad_subject`).

Contract 14.1.0 leaves how an operator compares a supplied value with its filter value to the existing property language, which these requirements of `local-feature-flag-evaluator` define: "Backend-compatible property-filter stringification", "Backend boolean gate and Unicode-lowercase exact property filters", "ASCII-lowercase string search property filters", "Multi-contains string search uses ANY semantics", "Numeric criteria use complete finite binary64 comparisons", "Date criteria compare normalized instants in the effective timezone" and "Semantic-version criteria use consistent normalization and range matching". The SDK SHALL compare the values of a config version 2 predicate as they define, and SHALL NOT throw for a predicate, as "Property matching criteria use a canonical operator inventory and result model" requires. Where those requirements differ from this capability or from contract 14.1.0, this capability and the contract win. The main differences are:

- A filter value is one that "Closed parsing of config version 2 documents" accepts. Any other, such as a missing value for an operator that reads one, or a string for `gt`, `gte`, `lt` or `lte` that does not hold a finite decimal number, makes the document unsupported, and `gt`, `gte`, `lt` and `lte` also take a JSON number.
- A key that the caller did not supply, or lists as known absent, cannot be decided, as the inputs above say. The known-absent results of those requirements do not apply.
- For `gt`, `gte`, `lt` and `lte`, a supplied string converts to a number as the range operators of the numeric requirement convert one, so `inf`, `infinity` and `nan` in any letter case convert too. A supplied value that does not convert is `invalid_property`, which cannot be decided, instead of a miss.
- Dates are read in the timezone of the inputs above, not in the effective timezone of the date requirement. A numeric property, or a string that converts to a number as the bullet above says, is Unix epoch seconds, fractional ones included, except that a negative one is rounded down to a whole second. A wall-clock time that a spring-forward transition skips is a miss, as the contract defines. An epoch that is not finite, or that is outside the years 1 to 9999 in UTC, cannot be decided.
- `regex` and `not_regex` follow the next paragraph.

`regex` and `not_regex` SHALL follow "Regular-expression criteria perform safe case-sensitive search" in `local-feature-flag-evaluator`, because the contract's shared cases do not define the regular-expression dialect or an execution budget: a case-sensitive search of the value's text, an end anchor `$` that does not match before a trailing line feed, and the portable subset outside which the SDK defers the criterion instead of returning its engine's result. Config version 2 differs from that requirement in two ways: a pattern that is not valid ends the evaluation with `invalid_regex` when evaluation reaches the predicate, instead of a miss; and the known-absent rule of that requirement does not apply, because a key listed as known absent cannot be decided here. An invalid pattern, a pattern or a value outside the portable subset, and a regular expression that fails to execute each end the evaluation with the reason `unsupported_definition`. The SDK SHALL NOT throw for any of them, and neither `not_regex` nor the predicate's `negation` turns one into a match.

#### Scenario Outline: A held-out person gets the default value before any rule (@server)
- **GIVEN** the string flag "example-display-key" has the default value "default", a holdout that "person-12" is in, and <rules>
- **WHEN** it is read locally for distinct id "person-12" with person properties `{"plan": "free"}`
- **THEN** the result is "default" with the reason code `holdout`, and no rule or variant
- **AND** no remote evaluation request is sent

  | rules |
  | no rules |
  | a rule that targets everyone with the value "targeted" |
  | a paused experiment rule that targets everyone |
  | a rule that needs the person property "color", which the caller did not supply |

#### Scenario: A person outside the holdout gets the result of the rules (@server)
- **GIVEN** the string flag "example-display-key" has a holdout that "person-5" is not in, and a rule that targets everyone with the value "targeted"
- **WHEN** it is read locally for distinct id "person-5"
- **THEN** the result is "targeted" with the reason code `targeting_match` and that rule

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
| Conclusive, `missing_group_key` included | The local record. No remote evaluation request for this flag. | The local record. | none |
| The evaluation cannot be decided: a missing person or group property, a key listed as known absent, a date that needs a timezone the SDK does not know, a group flag whose group types the SDK does not know, or a supplied value that "Ordered evaluation of config version 2 flags" leaves undecided | Remote fallback for this flag | No value: the flag is unresolved | `missing_context` |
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

### Requirement: Inactive config version 2 flags

For a config version 2 entry with `active: false`, the SDK SHALL return a conclusive result before it reads any rule, whether or not the document is supported: the value `null`, the reason code `flag_disabled`, config version 2, and no rule or variant. The result is never inconclusive, never unresolved, and never falls back. Legacy getters render it as `false` with no payload, the result of an inactive config version 1 flag. A typed read, in an SDK that has typed reads, returns the caller's default.

This requirement covers config version 2 entries only. An inactive entry whose `filters.version` selects neither config version 1 nor config version 2 by the version rule of "The config version selects the evaluator" in `local-feature-flag-evaluator`, such as `3`, `"2"`, `true` or `null`, is unsupported: the SDK cannot know what an unknown config version means, and no local event claims config version 2 for it.

Why: the flags service leaves an inactive flag out of every response, so a fallback can never return a value for it. An inactive flag is off whatever its rules say.

#### Scenario Outline: An inactive flag is off whatever its rules say (@server)
- **GIVEN** the inactive config version 2 flag "example-display-key" has <document>
- **WHEN** it is read locally for distinct id "person-example" with person properties `{"plan": "pro"}`
- **THEN** the result has the value `null` and the reason code `flag_disabled`, with no rule or variant
- **AND** the legacy getter returns `false` with no payload
- **AND** no remote evaluation request is sent

  | document |
  | a boolean rule that targets everyone with `true`, and the default value `true` |
  | an experiment rule that would assign a variant |
  | a rule that needs the person property "color", which the caller did not supply |
  | a rule of an unknown rule type |

### Requirement: The local record

The SDK SHALL hold a conclusive local result as the record that a `/flags?v=4` response carries for the same result, so that every read path, snapshot and event treats a local record and a remote record alike:

- `value`: the typed value, a boolean, string, number, object or `null`;
- `reason.code`: the reason code;
- `reason.condition_index`: the zero-based index of the rule that ended the evaluation, or `null` when no rule did;
- `metadata.config_version`: `2`;
- `metadata.rule_id` and `metadata.rule_type`: the rule that ended the evaluation, for a reason code that names a rule;
- `metadata.variant_key`: the assigned variant, for `experiment_split` only;
- `metadata.id`, `metadata.version` and `metadata.has_experiment`: from the definition, read from the definitions snapshot that produced the result. The definitions entry schema makes `version` optional and nullable and `has_experiment` optional. A field that the definition leaves out, sets to `null` or gives a value of the wrong type is left out of the record, and the record is not failed for it. `$feature_flag_called` then omits that property, as "Flag definition identity on flag-called events" in `feature-flag-called-tracker` defines, and a missing `has_experiment` stays unknown, never `false`, so "Minimal event mode for non-experiment flags" sends the full event.

The record SHALL NOT carry an experiment ID, a holdout ID or an assignment seed, and SHALL NOT be marked `failed`. Legacy getters SHALL render it as they render a `/flags?v=4` record: a boolean as it is, a string as the string, `null` as `false`, and a number or an object as `true`, with the value as its payload, which payload getters return decoded. A change that a caller makes to a returned object SHALL NOT change the definition or a later result.

A payload getter that takes a match value from the caller SHALL use that value for a config version 2 flag, as `get-feature-flag-payload` defines, and SHALL NOT replace it with the evaluated value. A config version 2 definition has no payloads to look the value up in: only a number or object value has a payload, the value itself, which legacy getters render as `true`. For a config version 2 definition that is inactive or whose document is supported, a match value therefore has no payload, and the SDK SHALL return no payload without evaluating the flag and without a remote evaluation request. The one exception is the match value `true` on a flag whose `return_type` is `number` or `object`: the SDK SHALL evaluate the flag as for a read without a match value, and SHALL return the evaluated value as the payload only when the legacy getters render that value as `true`. A definition of an unknown config version, or with a document that the SDK cannot read, falls back as any read of that flag does.

#### Scenario Outline: Legacy getters render each return type (@server)
- **GIVEN** the config version 2 flag <flag> evaluates locally to <value> for distinct id "person-example"
- **WHEN** the legacy flag getter and the legacy payload getter read it
- **THEN** the flag getter returns <rendering> and the payload getter returns <payload>

  | flag | value | rendering | payload |
  | "layout-preview" | `true` | `true` | no payload |
  | "checkout-copy" | `"short"` | `"short"` | no payload |
  | "results-per-page" | `20` | `true` | `20` |
  | "search-ranking" | `{"model": "semantic", "boost": 1.5}` | `true` | `{"model": "semantic", "boost": 1.5}` |

#### Scenario Outline: A match value without a payload is not evaluated (@server)
- **GIVEN** the config version 2 flag <flag>
- **WHEN** the legacy payload getter reads it for distinct id "person-example" with the match value <match_value> and no person properties
- **THEN** it returns no payload
- **AND** no remote evaluation request is sent

  | flag | match_value |
  | "checkout-copy", a string flag whose first rule needs the person property "plan" | `"green"` |
  | "results-per-page", a number flag | `false` |

#### Scenario: The match value true reads a number flag's evaluated value (@server)
- **GIVEN** the number flag "results-per-page" evaluates locally to `20` for distinct id "person-example"
- **WHEN** the legacy payload getter reads it for distinct id "person-example" with the match value `true`
- **THEN** it returns the payload `20`
- **AND** no remote evaluation request is sent

### Requirement: Events of locally evaluated config version 2 flags

A read of a locally evaluated config version 2 flag SHALL send the events that a remote result with the same record sends, built by the same step from the local record, with `locally_evaluated` set to `true`. `$feature_flag_called` carries the config version 2 attribution of `feature-flag-called-tracker` and the definition's `$feature_flag_id` and `$feature_flag_version`. A complete experiment split also sends `$experiment_exposure`, as `experiment-exposure` defines. When the caller passed groups, both events carry them as `$groups`, with each key as the caller passed it. The dedupe keys do not change, so a remote result that repeats a local assignment is not a second exposure. A result that a remote fallback supplied keeps `locally_evaluated` `false`. Evaluating a flag only to resolve a dependency sends no event.

#### Scenario: A locally evaluated targeted release sends its flag-called event (@server)
- **GIVEN** the config version 2 flag "layout-preview" (id 302, version 7) evaluates locally to `true` from the targeted release rule "11111111-1111-4111-8111-111111111111"
- **WHEN** it is read and captures are flushed
- **THEN** one `$feature_flag_called` event is received with:
  | property | value |
  | locally_evaluated | true |
  | $feature_flag_config_version | 2 |
  | $feature_flag_reason_code | targeting_match |
  | $feature_flag_rule_id | 11111111-1111-4111-8111-111111111111 |
  | $feature_flag_rule_type | targeted_release |
  | $feature_flag_response | true |
  | $feature_flag_id | 302 |
  | $feature_flag_version | 7 |
- **AND** it has no `$feature_flag_reason` and no `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is received

#### Scenario: A locally evaluated experiment split sends both events (@server)
- **GIVEN** the number flag "results-per-page" assigns distinct id "person-example" the variant "control", with the value `20`, from the experiment rule "11111111-1111-4111-8111-111111111111"
- **WHEN** it is read and captures are flushed
- **THEN** one `$experiment_exposure` event is received with `locally_evaluated` true, `$feature_flag_variant_key` "control", `$feature_flag_rule_id` "11111111-1111-4111-8111-111111111111" and `$feature_flag_response` true
- **AND** the `$feature_flag_called` event has `$feature_flag_reason_code` "experiment_split" and `$feature_flag_variant_key` "control"

#### Scenario: An inactive flag reports flag_disabled without a rule (@server)
- **GIVEN** the config version 2 flag "seasonal-theme" is inactive
- **WHEN** it is read and captures are flushed
- **THEN** one `$feature_flag_called` event is received with `locally_evaluated` true, `$feature_flag_config_version` 2, `$feature_flag_reason_code` "flag_disabled" and `$feature_flag_response` false
- **AND** it has no `$feature_flag_rule_id`, `$feature_flag_rule_type` or `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is received

#### Scenario: A remote fallback reports the remote record (@server)
- **GIVEN** local evaluation of "example-display-key" is inconclusive, and the remote fallback returns a config version 2 record
- **WHEN** it is read and captures are flushed
- **THEN** the `$feature_flag_called` event has `locally_evaluated` false and the attribution of the remote record

#### Scenario: A locally evaluated split of a group flag carries the groups (@server)
- **GIVEN** the group flag "example-display-key" assigns the group "org-example" the variant "test_b", with the value "red", from the experiment rule "11111111-1111-4111-8111-111111111111"
- **WHEN** it is read for distinct id "person-example" with groups `{"organization": "org-example"}` and captures are flushed
- **THEN** one `$feature_flag_called` event and one `$experiment_exposure` event are received for distinct id "person-example"
- **AND** both have `$groups` `{"organization": "org-example"}`, `$feature_flag_variant_key` "test_b", `$feature_flag_response` "red" and `locally_evaluated` true

### Requirement: Dates are read in the project's timezone

The config version 2 evaluator SHALL read a date, or a date and time, without an offset, in a filter value and in a property value, and a relative date, in the project's timezone when the SDK knows it, as "Definition snapshots retain the project's timezone" in `flag-definition-loader` defines. The flags service reads such dates in the project's timezone, and counts a relative date back from the current time on the wall clock of that timezone.

- With a known timezone, the SDK SHALL pass it to the config version 2 evaluator, which reads dates without an offset and relative dates in it, as contract 14.1.0 of the public rules v2 contract defines (`v2_boolean.property.timezone`, `v2_boolean.property.wall_clock_no_offset` and the `relative_dst` cases).
- With an unknown timezone, the SDK SHALL pass no timezone. A predicate that compares a date without an offset, in its filter value or in the supplied property value, or a relative date, cannot be decided: the evaluation ends there as inconclusive with the reason `missing_context`, as "Local outcomes use the existing fallback paths" defines.
- The evaluator SHALL read the supplied property value before it asks for the timezone, as the flags service does. A property value that is not a date is a no-match in every timezone, so the predicate decides without one.

A value with `Z` or an offset denotes that instant, and Unix epoch seconds denote theirs, with or without a timezone. The local corpus of contract 14.1.0 pins these outcomes with its `unknown_timezone` cases. The SDK SHALL NOT use the host's timezone. The only exception is the in-process replay of "Evidence for the harness capability", which passes each case's own timezone.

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

An SDK SHALL replay in process, through its config version 2 evaluator, every case of the boolean, value, experiment, group and local evaluation corpora and the hash vectors of contract 14.1.0, and SHALL check each case against the local outcome that `rules/local_outcomes.json` gives it. The replay evaluates each case with its own context, through a private test seam where the public API cannot pass it: a complete person or group property map, the case's current time and timezone (no timezone when it is `null`), and the hash that a white-box hash case fixes. The SDK SHALL also replay in process, through its config version 2 parser, every config fixture of contract 14.1.0 that `manifest.json` lists under `fixtures/config/`: every `invalid` fixture is unsupported, and every `valid` fixture parses, except `group_all_rule_types`. That group flag has a predicate of type `person`, which "Closed parsing of config version 2 documents" marks unsupported. Some parser rules of the contract, such as an empty `exact` list or an object value, have a config fixture and no corpus case. The SDK SHALL declare the harness capability `feature_flags_local_evaluation_v2` only in a release that requests `v=2`, and only when both replays and the harness's black-box local evaluation suite pass.

#### Scenario: The capability is declared with the version 2 request (@server)
- **GIVEN** an SDK release that evaluates config version 2 flags but does not yet request `v=2`
- **WHEN** its harness adapter reports its capabilities
- **THEN** it does not declare `feature_flags_local_evaluation_v2`

### Requirement: Group flags are evaluated for the group key

A config version 2 flag with an `aggregation_group_type_index` is assigned by one group type: the name that the definitions' `group_type_mapping` gives that index. The SDK SHALL evaluate it as contract 14.1.0 of the public rules v2 contract defines, with a group key in place of the distinct ID and the properties of the group in place of the person properties, so everyone in a group gets the same result.

The SDK SHALL resolve the group key once, before it checks the holdout, from the value that the caller passed in `groups` for the flag's group type:

| Value | Group key |
| --- | --- |
| a string that is not empty | the string, unchanged |
| a number equal to an integer from -(2^53 - 1) to 2^53 - 1 | the decimal digits of that integer: `42` and `42.0` are both `"42"` |
| anything else: no value, `null`, an empty string, a boolean, a fraction, a larger integer, a list or an object | none |

A flag whose index is not in `group_type_mapping` has no group key either.

Without a group key, the result is `null` with the reason code `missing_group_key`, and names no rule and no variant, whatever the flag's holdout, rules and `default_value` are. The result is conclusive, and the SDK SHALL NOT send a remote evaluation request for it: the flags service has the same groups to read and returns the same result.

When the definitions have no `group_type_mapping`, or a `null` one, for example because a definition cache left it out, the SDK does not know the flag's group type. The evaluation of a group flag SHALL then end as inconclusive with the reason `missing_context`, whatever the caller passed in `groups`. An empty mapping is not a missing one: it says that the project has no group types.

The group key is the identifier of the holdout, rollout and variant hashes, with the prefixes, salts and 200-character cut of a person flag.

A predicate of a group flag reads the properties that the caller supplied in `group_properties` for the flag's group type. The SDK SHALL NOT read the person properties, or the properties of another group type, for it. That map is partial, as the map of person properties is: a key that the caller did not supply, or lists as known absent for the group type, cannot be decided. Without a map for the group type, no key is supplied.

The property `$group_key` is the group key itself, in full and as text. The SDK SHALL always know it, also without a map for the group type. A `$group_key` that the caller supplied, or lists as known absent, SHALL NOT change it.

Config version 1 group flags do not change. "Per-condition aggregation selects property context and bucketing identity" in `local-feature-flag-evaluator` defines them, and it reads group keys and group type indexes by other rules.

Scenarios that pass a JSON null, a boolean, a list or an object as a group key are labeled `@json_group_keys_capable`, as in `local-feature-flag-evaluator`.

Why: everyone in a group must get the same result, and the SDK and the flags service must agree on it. A local result for the distinct ID, or for a key that the flags service reads in another way, would break this.

#### Scenario Outline: A group flag without a group key has no value and sends no request (@server)
- **GIVEN** the group flag "example-display-key" has `aggregation_group_type_index` 0, the default value "standard", and a rule that targets everyone with the value "compact"
- **AND** the definitions have the `group_type_mapping` <mapping>
- **WHEN** it is read locally for distinct id "person-example" with <groups>
- **THEN** the result has the value `null` and the reason code `missing_group_key`, with no rule or variant
- **AND** the legacy getter returns `false`
- **AND** no remote evaluation request is sent

  | mapping | groups |
  | `{"0": "organization"}` | no groups |
  | `{"0": "organization"}` | groups `{"organization": ""}` |
  | `{"0": "organization"}` | groups `{"organization": 7.5}` |
  | `{"0": "organization"}` | groups `{"organization": 9007199254740992}` |
  | `{"0": "organization", "1": "workspace"}` | groups `{"workspace": "workspace-example"}` |
  | `{}` | groups `{"organization": "org-example"}` |

#### Scenario Outline: A group key that is not a string or a number is no group key (@server @json_group_keys_capable)
- **GIVEN** the group flag "example-display-key" has `aggregation_group_type_index` 0, and a rule that targets everyone with the value "compact"
- **WHEN** it is read locally with the group "organization" set to <key>
- **THEN** the result has the value `null` and the reason code `missing_group_key`, with no rule or variant
- **AND** no remote evaluation request is sent

  | key |
  | JSON `null` |
  | `true` |
  | `[]` |
  | `{}` |

#### Scenario: A numeric group key is read as its decimal digits (@server)
- **GIVEN** the group flag "example-display-key" has one rule that targets the group whose `$group_key` is "42" with the value "compact"
- **WHEN** it is read locally with groups `{"organization": 42.0}` and no group properties
- **THEN** the result is "compact" with the reason code `targeting_match`
- **AND** no remote evaluation request is sent

#### Scenario Outline: The group decides the holdout, not the person (@server)
- **GIVEN** the group flag "example-display-key" has a holdout, and a rule that targets everyone with the value "targeted"
- **AND** the holdout has the identifiers "person-12" and "org-17" in it, and neither "person-example" nor "org-example"
- **WHEN** it is read locally for distinct id <distinct_id> with groups <groups>
- **THEN** the result has the reason code <reason>

  | distinct_id | groups | reason |
  | "person-example" | `{"organization": "org-17"}` | `holdout` |
  | "person-12" | `{"organization": "org-example"}` | `targeting_match` |

#### Scenario: A group flag reads the properties of its own group type (@server)
- **GIVEN** the definitions have the `group_type_mapping` `{"0": "organization", "1": "workspace"}`
- **AND** the group flag "example-display-key" has `aggregation_group_type_index` 1 and two rules in this order: workspace "plan" is "enterprise" returns "enterprise plan"; workspace "plan" is "team" returns "team plan"
- **WHEN** it is read locally with person properties `{"plan": "enterprise"}`, groups `{"organization": "org-example", "workspace": "workspace-example"}` and group properties `{"organization": {"plan": "enterprise"}, "workspace": {"plan": "team"}}`
- **THEN** the result is "team plan" with the reason code `targeting_match` and the second rule
- **AND** no remote evaluation request is sent

#### Scenario Outline: A missing group property ends the evaluation (@server)
- **GIVEN** the group flag "example-display-key" has two rules in this order: organization "plan" is "enterprise" returns "first"; everyone returns "second"
- **WHEN** it is read locally with person properties `{"plan": "enterprise"}`, groups `{"organization": "org-example"}` and <group_properties>
- **THEN** local evaluation is inconclusive with the reason `missing_context`
- **AND** neither "first" nor "second" is returned as a local result

  | group_properties |
  | no group properties |
  | group properties `{"organization": {"region": "north"}}` |
  | group properties `{"workspace": {"plan": "enterprise"}}` |

#### Scenario: A supplied $group_key does not replace the group key (@server)
- **GIVEN** the group flag "example-display-key" has two rules in this order: `$group_key` is "org-other" returns "other group"; `$group_key` is "org-example" returns "this group"
- **WHEN** it is read locally with groups `{"organization": "org-example"}` and group properties `{"organization": {"$group_key": "org-other"}}`
- **THEN** the result is "this group" with the reason code `targeting_match` and the second rule

#### Scenario: Definitions without group types leave a group flag undecided (@server)
- **GIVEN** the SDK read definitions without a `group_type_mapping` from a definition cache
- **AND** they hold the group flag "example-display-key", with a rule that targets everyone
- **WHEN** it is read with groups `{"organization": "org-example"}`
- **THEN** local evaluation is inconclusive with the reason `missing_context`
- **AND** one remote evaluation request is sent for the flag, with the same groups

