## MODIFIED Requirements

### Requirement: Closed parsing of config version 2 documents

The SDK SHALL read each config version 2 `filters` document with a closed parser. It SHOULD parse a document once, when it loads the definitions, and evaluate the parsed form on each read. The parser SHALL accept exactly the documents that contract 13.0.0 of the public rules v2 contract accepts, as released in posthog-sdk-test-harness 1.42.0: `contracts/feature_flag_rules_v2/schemas/config.schema.json`, its literal registry and its semantic constraints. A later major version of the contract can change that set, and this spec moves to it only in a change of its own. It SHALL mark every other document unsupported, including a document with an unknown return type, rule type, property type, operator, `on_rollout_miss` policy, assignment target or assignment algorithm; a field that a closed object does not define; a missing required field; or a value of the wrong JSON type or outside its range. The parser SHALL ignore the presentation fields that the contract allows and evaluators do not read: a rule's `description` and `metadata`, and a predicate's `label`.

The parser SHALL accept the `value` of a `person` predicate only in the shape its operator reads, as the config schema of contract 13.0.0 defines it. A predicate without an operator, or with a null operator, reads as `exact`.

| Operator | Value |
| --- | --- |
| `exact`, `is_not` | a string, a boolean, or a non-empty list of strings and booleans |
| `icontains`, `not_icontains`, `starts_with`, `not_starts_with`, `ends_with`, `not_ends_with`, `regex`, `not_regex`, `semver_*`, `is_date_*` | a string |
| `icontains_multi`, `not_icontains_multi` | a list of strings |
| `gt`, `gte`, `lt`, `lte` | a number, or a string that holds a finite decimal number |

A null or missing `value` is invalid for every operator in the table. Any other shape, such as a number for `exact`, a nested list or an object, makes the document unsupported. `is_set` and `is_not_set` ignore the value.

A string holds a finite decimal number when the whole string matches the config schema's pattern `^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$`, the complete decimal grammar of "Numeric criteria use complete finite binary64 comparisons" in `local-feature-flag-evaluator`, and the number it reads as is finite in binary64, as the semantic constraint `numeric_string_finite` requires. So `"+5"`, `".5"`, `"5."` and `"07"` are numbers, and `"abc"`, `"Infinity"`, `"1e999"`, `" 7"` and `"7\n"` make the document unsupported.

The parser SHALL accept only `true` or `false` as the `default_value` of a boolean flag, so a boolean document with a null `default_value` is unsupported. A null `default_value` stays valid for a string, number or object flag.

Until the contract defines how to evaluate them, the SDK SHALL also mark unsupported a document that aggregates by group (`aggregation_group_type_index`) or has a predicate of type `group`, `cohort` or `flag`. Such a flag falls back to the flags service. The SDK SHALL also mark unsupported a document with a `person` predicate whose operator is `in`, `not_in` or `flag_evaluates_to`, or whose `group_type_index` is not null. The contract's config schema rejects these, as the flags service does: those operators belong to cohort and flag predicates and a person predicate reads no group.

An unsupported document makes the whole flag unsupported. The SDK SHALL NOT evaluate any rule of it, including a rule that comes before the unsupported part. Other entries of the feed are not affected.

Why: a document written for a newer contract can change the meaning of the rules the parser does recognise. A parser that evaluates what it recognises and skips the rest returns a value that the flags service would not. The flags service compares the value of a text operator by its JSON text, so `7` matches the property `"7"` and `7.0` does not. A reader that parses both to the same number cannot tell which one the service compares, so the contract requires a string there.

#### Scenario: An unknown rule type in a later rule makes the whole flag unsupported (@server)
- **GIVEN** the config version 2 flag "future-rule-type" has a first rule that targets everyone with the value `true`, and a second rule of rule type "scheduled_release"
- **WHEN** "future-rule-type" is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the first rule's value is not returned as a local result

#### Scenario: An unknown field in a later rule makes the whole flag unsupported (@server)
- **GIVEN** the config version 2 flag "future-rule-field" has a first rule that targets everyone with the value "compact", and a second rule that carries the field "schedule"
- **WHEN** "future-rule-field" is read locally for distinct id "person-example"
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`

#### Scenario Outline: Group, cohort and flag targeting are unsupported for now (@server)
- **GIVEN** a config version 2 flag whose document has <construct>
- **WHEN** the flag is read locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`

  | construct |
  | `aggregation_group_type_index` 0 |
  | a predicate of type `group` |
  | a predicate of type `cohort` |
  | a predicate of type `flag` |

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

#### Scenario: Open objects do not make a document unsupported (@server)
- **GIVEN** the config version 2 flag "layout-preview" has a rule with a `description`, rule `metadata` `{"display_color": "blue"}` and a predicate `label`
- **WHEN** "layout-preview" is read locally
- **THEN** it is evaluated, and the `description`, `metadata` and `label` do not change the result

### Requirement: Ordered evaluation of config version 2 flags

The SDK SHALL evaluate a parsed config version 2 flag as contract 13.0.0 of the public rules v2 contract defines. Its result SHALL equal the expected value, reason code, rule and variant of every case of the contract's evaluation corpora that the contract's local outcome table (`rules/local_outcomes.json`) marks `conclusive`, and it SHALL return no value for every case that the table marks `inconclusive`.

Rules are tried in stored order, and the predicates of a rule are checked in stored order. The first predicate that does not match ends that rule, and evaluation moves on to the next rule. The first predicate that the SDK cannot decide ends the whole evaluation as inconclusive. The SDK SHALL NOT skip a rule it cannot decide to try a later rule, because an earlier rule that matches is terminal.

The SDK SHALL evaluate with these inputs:

- the identifier: the distinct ID, as a string. The SDK SHALL ignore the entry's `ensure_experience_continuity` and `bucketing_identifier`, as the flags service does for a config version 2 flag: experience continuity never leaves such a flag unresolved, and a device ID never replaces the distinct ID;
- the person properties that the caller supplied, as a partial map, with the property `distinct_id` set to the distinct ID when the caller did not supply that key. The flags service and config version 1 local evaluation add it the same way, so a predicate on `distinct_id` is decided locally. A key that the caller did not supply is unknown, not absent, so no predicate on it can be decided, including `is_not_set`. In an SDK that accepts the known-absence input of `local-feature-flag-evaluator`, a key that the caller lists as known absent cannot be decided either, and the SDK SHALL NOT read a value that the caller also supplied for it. The remote fallback carries the listing, as "Remote fallback carries known-absent keys" in `local-feature-flag-evaluator` defines;
- explicit exact matching when the definitions snapshot's `property_matching_version` is `2`, as "Definition snapshots retain the property matching version" in `flag-definition-loader` defines;
- UTC as the timezone (see "Dates are read in UTC").

A predicate also cannot be decided when the supplied value is one that the contract's cases mark `invalid_property`, such as `null` for `gt`, or when the SDK cannot reproduce how the flags service reads a value that the contract does not pin, for example a date format that the contract does not list. The SDK SHALL NOT treat such a predicate as a match or as a miss. A supplied value whose result the contract pins keeps that result: a string that is neither a date nor a number, for a date operator, or not a version, for a semantic-version operator, is a miss (`v2_boolean.property.date_bad_subject`, `v2_boolean.property.semver_bad_subject`).

Contract 13.0.0 leaves how an operator compares a supplied value with its filter value to the existing property language, which these requirements of `local-feature-flag-evaluator` define: "Backend-compatible property-filter stringification", "Backend boolean gate and Unicode-lowercase exact property filters", "ASCII-lowercase string search property filters", "Multi-contains string search uses ANY semantics", "Numeric criteria use complete finite binary64 comparisons", "Date criteria compare normalized instants in the effective timezone" and "Semantic-version criteria use consistent normalization and range matching". The SDK SHALL compare the values of a config version 2 predicate as they define, and SHALL NOT throw for a predicate, as "Property matching criteria use a canonical operator inventory and result model" requires. Where those requirements differ from this capability or from contract 13.0.0, this capability and the contract win. The main differences are:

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

### Requirement: Evidence for the harness capability

An SDK SHALL replay in process, through its config version 2 evaluator, every case of the boolean, value, experiment and local evaluation corpora and the hash vectors of contract 13.0.0, and SHALL check each case against the local outcome that `rules/local_outcomes.json` gives it. The replay evaluates each case with its own context, through a private test seam where the public API cannot pass it: a complete property map, the case's timezone and current time, and the hash that a white-box hash case fixes. The SDK SHALL also replay in process, through its config version 2 parser, every config fixture of contract 13.0.0 that `manifest.json` lists under `fixtures/config/`: every `invalid` fixture is unsupported, every `valid` fixture with only person targeting parses, and a `valid` fixture that aggregates by group (`string_group_assignment`, `group_all_rule_types`) is unsupported locally, as "Closed parsing of config version 2 documents" requires. Some parser rules of the contract, such as an empty `exact` list or an object value, have a config fixture and no corpus case. The SDK SHALL declare the harness capability `feature_flags_local_evaluation_v2` only in a release that requests `v=2`, and only when both replays and the harness's black-box local evaluation suite pass.

#### Scenario: The capability is declared with the version 2 request (@server)
- **GIVEN** an SDK release that evaluates config version 2 flags but does not yet request `v=2`
- **WHEN** its harness adapter reports its capabilities
- **THEN** it does not declare `feature_flags_local_evaluation_v2`
