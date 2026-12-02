## MODIFIED Requirements

### Requirement: Unsupported property-filter types are inconclusive

The local evaluator SHALL handle a property filter by its `type` field:

| `type` | Local handling |
| --- | --- |
| `person` | Match against caller-supplied person properties. |
| `group` | Match against caller-supplied properties for the filter's group type. |
| `cohort` | Evaluate cohort membership, as the specialized cohort matching requirement defines. |
| `flag` | In a flag condition, evaluate the dependency, as the flag dependency filter requirement defines. In a dynamic cohort, follow the `flag` leaf rules below. |

Any other value, including `person_metadata`, a type the flags service adds after the SDK shipped, and a `type` field that is omitted, JSON `null`, or an empty string, SHALL make the filter inconclusive with the `unsupported_definition` cause. The SDK SHALL NOT match such a filter against a caller-supplied person or group property with the same key. The flags service reads a `person_metadata` filter from the persons table, not from person properties, so a caller's `created_at` person property doesn't satisfy a first-seen filter on the server and SHALL NOT satisfy it locally.

A filter without a usable `type` can still reach an SDK, because `/flags/definitions/` serves older stored definitions without adding one, but the flags service never reads it as a `person` filter. Its `PropertyFilter` requires `type`, so it can't parse such a filter: in a flag condition it skips the whole flag, returns no value for it, and sets `errors_while_computing_flags`. A dynamic-cohort leaf without a usable `type` parses as an unsupported leaf that never matches. An SDK that matched the filter against person properties would resolve a flag the flags service doesn't resolve. An SDK that decodes `type` into a plain string SHALL treat an empty string the same as an omitted field.

Because the flags service skips the whole flag, a filter without a usable `type` in any flag condition SHALL make the whole flag inconclusive with the `unsupported_definition` cause before any condition is evaluated. Another condition that matches, a definitively false filter in the same condition, and `early_exit` SHALL NOT resolve the flag locally. A dynamic-cohort leaf without a usable `type` is not a flag condition filter: it follows the per-leaf rule below.

The rule applies to flag condition filters and to dynamic-cohort leaves, with one exception for `flag` leaves. The flags service doesn't resolve a flag dependency inside a cohort. It parses a dynamic-cohort leaf of type `flag` as an ordinary property filter, so:

- A `flag` leaf whose `key` is missing, JSON `null`, or neither a string nor a number makes the service fail the whole cohort, because the service parses the key before it reads the operator. The SDK SHALL check the key first and SHALL make the cohort inconclusive with the `unsupported_definition` cause, whatever the operator and even when another leaf would decide the group, and the flag SHALL fall back to remote evaluation.
- A `flag` leaf with a string or numeric `key` and the `flag_evaluates_to` operator SHALL be a definitive no-match whatever the referenced flag evaluates to, because the service's property matcher rejects that operator. Its `negation` SHALL then apply, so a negated leaf matches. The SDK SHALL NOT evaluate the referenced flag and SHALL NOT report the leaf as an unsupported definition.
- A `flag` leaf with a string or numeric `key` and any other operator SHALL be matched against caller-supplied person properties under its `key`, like a `person` leaf.

An unsupported leaf SHALL follow the existing cohort composition rules: it is one inconclusive input to three-valued `AND`/`OR`, and neither leaf `negation` nor an outer `not_in` turns it into a match. Within a flag condition, another filter that is definitively false SHALL still make the condition a no-match when the unsupported filter has a `type` value; a filter without a usable `type` makes the whole flag inconclusive instead.

The SDK SHALL check the filter type before it applies the known-absent table. A known-absent listing SHALL NOT resolve an unsupported filter, even when its key is listed. The unsupported filter SHALL affect only the flags that use it; other flags keep evaluating locally.

#### Scenario Outline: A person_metadata cohort leaf is inconclusive regardless of caller properties (@server)
- **GIVEN** local feature flag "first-seen" requires membership in a dynamic cohort with one leaf of type `person_metadata`, key `created_at`, operator `is_date_after`, and condition value "2025-01-01"
- **WHEN** local feature flag "first-seen" is evaluated <property-context>
- **THEN** local evaluation should be inconclusive for "first-seen"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

  | property-context |
  | with person property `created_at` equal to "2026-06-01" |
  | with person property `created_at` equal to "2020-06-01" |
  | without person properties |
  | with person property key `created_at` listed as known absent |

#### Scenario: A person filter on created_at still matches caller properties (@server)
- **GIVEN** local feature flag "created-person-prop" has a condition filter with type `person` on key `created_at`, operator `is_date_after`, and condition value "2025-01-01"
- **WHEN** local feature flag "created-person-prop" is evaluated with person property `created_at` equal to "2026-06-01"
- **THEN** the local evaluation result should be true

#### Scenario Outline: A filter without a usable type is inconclusive (@server)
- **GIVEN** local feature flag "created-untyped" has a condition filter with <type-state> on key `created_at`, operator `is_date_after`, and condition value "2025-01-01"
- **WHEN** local feature flag "created-untyped" is evaluated <property-context>
- **THEN** local evaluation should be inconclusive for "created-untyped"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

  | type-state | property-context |
  | the `type` field omitted | with person property `created_at` equal to "2026-06-01" |
  | a JSON `null` type | with person property `created_at` equal to "2026-06-01" |
  | an empty-string type | with person property `created_at` equal to "2026-06-01" |
  | the `type` field omitted | with person property key `created_at` listed as known absent |

#### Scenario: A filter without a usable type defers the flag even when another condition matches (@server)
- **GIVEN** local feature flag "untyped-or-catch-all" has a first condition with a filter with the `type` field omitted on key `plan`, operator `exact`, and condition value "pro"
- **AND** its second condition is a catch-all with rollout percentage `100.0`
- **WHEN** local feature flag "untyped-or-catch-all" is evaluated with person property `plan` equal to "free"
- **THEN** local evaluation should be inconclusive for "untyped-or-catch-all"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

#### Scenario: A filter without a usable type defers the flag even when a sibling filter is false (@server)
- **GIVEN** local feature flag "untyped-and-false" has one condition with a filter with the `type` field omitted on key `region` and a `person` filter requiring `plan` to equal "pro"
- **WHEN** local feature flag "untyped-and-false" is evaluated with person property `plan` equal to "free"
- **THEN** local evaluation should be inconclusive for "untyped-and-false"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

#### Scenario Outline: A cohort leaf without a usable type is inconclusive (@server)
- **GIVEN** local feature flag "cohort-untyped" requires membership in a dynamic cohort with one leaf with <type-state> on key `plan`, operator `exact`, and condition value "pro"
- **WHEN** local feature flag "cohort-untyped" is evaluated with person property `plan` equal to "pro"
- **THEN** local evaluation should be inconclusive for "cohort-untyped"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

  | type-state |
  | the `type` field omitted |
  | a JSON `null` type |
  | an empty-string type |

#### Scenario Outline: Negation does not turn an unsupported cohort leaf into a match (@server)
- **GIVEN** local feature flag "first-seen" requires membership in a dynamic cohort with one `person_metadata` leaf on key `created_at`
- **AND** <negation>
- **WHEN** local feature flag "first-seen" is evaluated with person property `created_at` equal to "2020-06-01"
- **THEN** local evaluation should be inconclusive for "first-seen"
- **AND** the negation should not turn it into a match

  | negation |
  | the leaf sets negation to true |
  | the flag's cohort operator is `not_in` |

#### Scenario: Another cohort leaf can still decide the group (@server)
- **GIVEN** local feature flag "first-seen-pro" requires membership in a dynamic cohort whose `AND` group has a `person_metadata` leaf on key `created_at` and a `person` leaf requiring `plan` to equal "pro"
- **WHEN** local feature flag "first-seen-pro" is evaluated with person property `plan` equal to "free"
- **THEN** the local evaluation result should be false
- **AND** the SDK should not require remote fallback

#### Scenario: An unrecognized filter type in a flag condition defers only that flag (@server)
- **GIVEN** local feature flag "future-type" has a condition filter of type "future_type" on key `plan` with operator `exact` and condition value "pro"
- **AND** local feature flag definitions include a flag "beta-ui" rolled out to distinct id "user-123"
- **WHEN** local feature flag "future-type" is evaluated for distinct id "user-123" with person property `plan` equal to "pro"
- **AND** local feature flag "beta-ui" is evaluated for distinct id "user-123"
- **THEN** local evaluation should be inconclusive for "future-type"
- **AND** the local evaluation result for "beta-ui" should be true

#### Scenario: A definitively false filter decides a condition with an unsupported filter (@server)
- **GIVEN** local feature flag "future-type-plan" has one condition with a filter of type "future_type" on key `region` and a `person` filter requiring `plan` to equal "pro"
- **WHEN** local feature flag "future-type-plan" is evaluated with person property `plan` equal to "free"
- **THEN** the local evaluation result should be false
- **AND** the SDK should not require remote fallback

#### Scenario Outline: A flag_evaluates_to cohort leaf never matches (@server)
- **GIVEN** local feature flag "parent" is enabled for every person
- **AND** local feature flag "cohort-dependent" requires membership in a dynamic cohort with one leaf of type `flag`, key "parent", operator `flag_evaluates_to`, and condition value <expected>
- **WHEN** local feature flag "cohort-dependent" is evaluated <property-context>
- **THEN** the local evaluation result should be false
- **AND** the SDK should not require remote fallback

  | expected | property-context |
  | `true` | without person properties |
  | `false` | without person properties |
  | `true` | with person property "parent" equal to `true` |

#### Scenario: A negated flag_evaluates_to cohort leaf matches (@server)
- **GIVEN** local feature flag "cohort-dependent" requires membership in a dynamic cohort with one leaf of type `flag`, key "parent", operator `flag_evaluates_to`, condition value `true`, and `negation` set to true
- **WHEN** local feature flag "cohort-dependent" is evaluated without person properties
- **THEN** the local evaluation result should be true
- **AND** the SDK should not require remote fallback

#### Scenario: A cohort flag leaf with another operator matches person properties (@server)
- **GIVEN** local feature flag "cohort-dependent" requires membership in a dynamic cohort with one leaf of type `flag`, key "parent", operator `exact`, and condition value `true`
- **WHEN** local feature flag "cohort-dependent" is evaluated with person property "parent" equal to `true`
- **THEN** the local evaluation result should be true

#### Scenario Outline: A cohort flag leaf without a usable key fails the cohort (@server)
- **GIVEN** local feature flag "cohort-dependent" requires membership in a dynamic cohort whose `AND` group has a negated `flag_evaluates_to` leaf <key-state> and a `person` leaf requiring `plan` to equal "pro"
- **WHEN** local feature flag "cohort-dependent" is evaluated with person property `plan` equal to "free"
- **THEN** local evaluation should be inconclusive for "cohort-dependent"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

  | key-state |
  | without a `key` |
  | with a JSON `null` key |
  | with an array key |
