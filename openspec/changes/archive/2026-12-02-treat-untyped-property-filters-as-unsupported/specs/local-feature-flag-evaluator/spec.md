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

Because the flags service skips the whole flag, a filter without a usable `type` in any flag condition SHALL make the whole flag inconclusive with the `unsupported_definition` cause. The SDK SHALL apply this check to every `filters.groups[].properties` filter once the definition is loaded, before the inactive-flag check, feature enrollment, holdout membership, and any condition. The service drops the flag when it parses the definitions, before it reads `active`, enrollment, or holdout, so an inactive flag, an enrolled person, and a held-out identifier SHALL NOT resolve the flag locally. Another condition that matches, a definitively false filter in the same condition, and `early_exit` SHALL NOT resolve it either. A flag that depends on such a flag SHALL be unresolved, as the flag dependency filter requirement defines, even when the referenced flag is inactive. A dynamic-cohort leaf without a usable `type` is not a flag condition filter: it follows the per-leaf rule below.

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

#### Scenario Outline: A filter without a usable type defers the flag before the inactive check, enrollment, and holdout (@server)
- **GIVEN** local feature flag "untyped-early" has a condition filter with the `type` field omitted on key `plan`, operator `exact`, and condition value "pro"
- **AND** <early-return>
- **WHEN** local feature flag "untyped-early" is evaluated <property-context>
- **THEN** local evaluation should be inconclusive for "untyped-early"
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** remote evaluation should remain eligible

  | early-return | property-context |
  | the flag is inactive | with person property `plan` equal to "pro" |
  | the flag has `feature_enrollment: true` | with person property `$feature_enrollment/untyped-early` equal to `true` |
  | the flag has holdout id 727 with exclusion percentage 100 | with person property `plan` equal to "pro" |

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

### Requirement: Flag dependency filters compare evaluated flag values

A condition filter with property type `flag` SHALL use the `flag_evaluates_to` operator and compare its expected value with the referenced flag's evaluated value. Expected boolean `true` SHALL match boolean `true` and any multivariate variant string, but SHALL NOT match boolean `false`. Expected boolean `false` SHALL match only boolean `false`. An expected string SHALL match only the identical multivariate variant string, using a case-sensitive comparison.

Dependency filters SHALL be ANDed with every other filter in their condition. A dependency filter's `key` SHALL identify the referenced feature-flag key.

A missing definition, unresolved dependency, or cycle SHALL make the dependent flag locally inconclusive and eligible for remote fallback. An inactive or filtered referenced definition remains resolvable as boolean `false`: a dependency expecting `false` matches definitively, while one expecting `true` definitively does not match. A referenced definition with a condition filter without a usable `type` SHALL NOT resolve as `false`, even when it is inactive or filtered: the flags service drops it when it loads the definitions and fails every flag that depends on it as a missing dependency, so the dependent flag SHALL be locally inconclusive with the `unresolved_dependency` cause and eligible for remote fallback.

The evaluator SHALL evaluate a referenced flag as if it were evaluated directly with the same inputs: the same distinct id, groups, person properties, group properties, and known-absent keys. The referenced flag SHALL use its own aggregation, so its conditions read the property context and bucketing identifier that its definition selects, not those of the condition that references it. The dependency filter SHALL compare only that evaluated value. The flags service does the same: it evaluates flags in dependency order, each with the full request context, and a dependency filter reads the stored result.

#### Scenario: Flag dependency filters compare evaluated values (@server)
- **GIVEN** flag "banner" has a `flag_evaluates_to` condition referencing flag "checkout"
- **WHEN** "checkout" is evaluated and compared with the dependency's expected value
- **THEN** the dependency filter should produce these results:

  | evaluated value | expected value | matches |
  | --- | --- | --- |
  | `true` | `true` | true |
  | `"test"` | `true` | true |
  | `false` | `false` | true |
  | `true` | `false` | false |
  | `"test"` | `"test"` | true |
  | `"test"` | `"Test"` | false |
  | `"control"` | `"test"` | false |

#### Scenario: An unresolved dependency is inconclusive (@server)
- **GIVEN** flag "banner" depends on a flag definition that is missing or cannot be resolved locally
- **WHEN** "banner" is evaluated locally
- **THEN** local evaluation should be inconclusive for "banner"
- **AND** remote evaluation should remain eligible

#### Scenario: A dependency is evaluated with its own aggregation (@server)
- **GIVEN** flag "org-parent" has flag-level aggregation for group type "organization" and requires group property "region" equal to "us"
- **AND** person-aggregated flag "person-child" requires "org-parent" to evaluate to true
- **WHEN** "person-child" is evaluated locally for organization "acme" with person property "region" set to "us" and group property "region" set to "eu"
- **THEN** "org-parent" should evaluate to false from the organization properties
- **AND** the local evaluation result for "person-child" should be false
- **AND** remote evaluation should not be required

#### Scenario: A dependency on a matching group flag reads the group's properties (@server)
- **GIVEN** flag "org-parent" has flag-level aggregation for group type "organization" and requires group property "region" equal to "us"
- **AND** person-aggregated flag "person-child" requires "org-parent" to evaluate to true
- **WHEN** "person-child" is evaluated locally for organization "acme" with person property "region" set to "eu" and group property "region" set to "us"
- **THEN** "org-parent" should evaluate to true from the organization properties
- **AND** the local evaluation result for "person-child" should be true
- **AND** remote evaluation should not be required

#### Scenario: A dependency whose only condition needs a missing group key resolves as false (@server)
- **GIVEN** flag "org-parent" has flag-level aggregation for group type "organization" and requires group property "tier" with operator `is_not_set`
- **AND** person-aggregated flag "person-child" requires "org-parent" to evaluate to true
- **WHEN** "person-child" is evaluated locally without an "organization" group and with group property key "tier" listed as known absent for group type "organization"
- **THEN** "org-parent" should evaluate to false
- **AND** the local evaluation result for "person-child" should be false
- **AND** remote evaluation should not be required

#### Scenario: An inactive dependency resolves as false (@server)
- **GIVEN** inactive flag `A` is retained as a dependency of active flags `B` and `C`
- **AND** `B` expects `A` to evaluate to false
- **AND** `C` expects `A` to evaluate to true
- **WHEN** `B` and `C` are evaluated locally
- **THEN** the dependency criterion for `B` should match
- **AND** the dependency criterion for `C` should not match

#### Scenario Outline: A dependency on an inactive flag with an untyped filter is unresolved (@server)
- **GIVEN** inactive flag `A` has a condition filter with the `type` field omitted
- **AND** active flag `dependent` expects `A` to evaluate to <expected>
- **WHEN** `dependent` is evaluated locally
- **THEN** local evaluation should be inconclusive for `dependent`
- **AND** the unresolved reason should be `unresolved_dependency`
- **AND** remote evaluation should remain eligible

  | expected |
  | `false` |
  | `true` |

### Requirement: Experiment holdouts precede release conditions

SDKs that evaluate downloaded flag definitions locally SHALL honor `filters.holdout`, containing an `id` and numeric `exclusion_percentage`. After the inactive-flag check, a held-out identifier SHALL resolve to the string `holdout-<id>` before release-condition properties, rollout percentages, condition variant overrides, or normal multivariate assignment are evaluated. The synthetic holdout variant SHALL NOT need to appear in `filters.multivariate.variants`. An inactive flag SHALL still resolve to `false`. A flag with a condition filter without a usable `type` SHALL stay inconclusive instead, as the unsupported property-filter type requirement defines, even for a held-out identifier.

Absent or null holdout configuration SHALL leave ordinary evaluation unchanged. A holdout object with a missing or null `id` or `exclusion_percentage` SHALL likewise be skipped, continuing ordinary evaluation without constructing a holdout variant. An identifier outside the holdout SHALL continue through ordinary release-condition evaluation. A holdout with both required fields present and non-null SHALL NOT be silently ignored or require remote evaluation solely because it is a holdout when the necessary local context is available. Existing fallback rules for otherwise unsupported features or unavailable context remain applicable. Single-flag, bulk, and dependency evaluation SHALL share these semantics. SDKs consuming server-evaluated values do not need a separate local holdout engine.

#### Scenario: Holdout wins over targeting and variant overrides (@server)
- **GIVEN** an active flag "checkout" has holdout id 727 with exclusion percentage 100
- **AND** its release conditions require an unavailable person property, have rollout percentage 0, and override the variant to "test"
- **AND** its multivariate variants contain only "control" and "test"
- **WHEN** the flag is evaluated locally
- **THEN** the result should be "holdout-727" without evaluating release conditions or requiring remote fallback

#### Scenario: Inactive flag remains disabled (@server)
- **GIVEN** an inactive flag has holdout id 727 with exclusion percentage 100
- **WHEN** the flag is evaluated locally
- **THEN** the result should be false

#### Scenario: No holdout preserves ordinary assignment (@server)
- **GIVEN** an active flag has no holdout configuration and a matching condition selecting "control"
- **WHEN** the flag is evaluated locally
- **THEN** the result should be "control"

#### Scenario: Incomplete holdout preserves ordinary assignment (@server)
- **GIVEN** an active flag has a holdout object with a missing or null `id` or `exclusion_percentage`
- **AND** a matching release condition selects "control"
- **WHEN** the flag is evaluated locally
- **THEN** the result should be "control" rather than a holdout variant

#### Scenario: Bulk and dependency evaluation preserve the holdout value (@server)
- **GIVEN** active flag "checkout" has holdout id 727 with exclusion percentage 100
- **AND** another flag depends on "checkout" equaling "holdout-727"
- **WHEN** the flags are evaluated locally in one bulk pass
- **THEN** "checkout" should resolve to "holdout-727"
- **AND** the dependency comparison should match that string rather than a regular variant

### Requirement: Feature enrollment precedes holdouts and release conditions

For an active downloaded flag without experience continuity whose `filters.feature_enrollment` is the boolean `true`, the local evaluator SHALL check the person property `$feature_enrollment/<flag key>` before holdout membership, release-condition filters, rollout percentages, and ordinary variant assignment. Exactly the JSON boolean `true` and the JSON string `"true"` SHALL mean enrolled. Any other present JSON value, including `null`, SHALL mean opted out. The evaluator SHALL return the corresponding boolean immediately rather than continuing through targeting, subject to the group-context support rule below. An inactive flag SHALL resolve to `false` before checking enrollment. A flag with a condition filter without a usable `type` SHALL stay inconclusive instead, as the unsupported property-filter type requirement defines, even for an enrolled person. An active flag with experience continuity SHALL remain locally inconclusive regardless of whether the enrollment property is supplied.

When the enrollment marker is absent, null, or false, the evaluator SHALL retain ordinary holdout and release-condition behavior. Single-flag, bulk, and flag-dependency evaluation SHALL use the same enrollment semantics. SDKs consuming server-evaluated values do not need a separate local enrollment engine.

#### Scenario Outline: Enrolled people do not need a matching release condition (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and no matching release condition
- **WHEN** it is evaluated with person property `$feature_enrollment/beta-feature` set to <value>
- **THEN** the flag value should be true without remote evaluation

Examples:
| value  |
| true   |
| "true" |

#### Scenario Outline: Present non-enrolled values override matching targeting (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and a release condition matching everyone
- **WHEN** it is evaluated with person property `$feature_enrollment/beta-feature` set to <value>
- **THEN** the flag value should be false without remote evaluation

Examples:
| value   |
| false   |
| "false" |
| 1       |
| 0       |
| null    |
| "True"  |
| ""      |
| []      |
| {}      |

#### Scenario Outline: Enrollment takes precedence over a holdout (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and a 100 percent holdout
- **WHEN** it is evaluated with person property `$feature_enrollment/beta-feature` set to <value>
- **THEN** the flag value should be <value> rather than a holdout variant
- **AND** no remote evaluation should be required

Examples:
| value |
| true  |
| false |

#### Scenario Outline: Inactive enrollment flags remain disabled (@server)
- **GIVEN** an inactive flag "beta-feature" has `feature_enrollment: true`
- **WHEN** it is evaluated with person properties <properties>
- **THEN** the flag value should be false without remote evaluation

Examples:
| properties                                |
| {"$feature_enrollment/beta-feature":true} |
| {}                                        |

#### Scenario Outline: An inactive enrollment marker preserves ordinary targeting (@server)
- **GIVEN** an active flag "beta-feature" has enrollment marker <marker> and a release condition matching everyone
- **WHEN** it is evaluated without an enrollment property
- **THEN** the flag value should be true without remote evaluation

Examples:
| marker  |
| absent  |
| null    |
| false   |

#### Scenario Outline: Bulk and dependency evaluation use enrollment values (@server)
- **GIVEN** active flag "beta-feature" has `feature_enrollment: true`
- **AND** another active flag "dependent" is enabled only when "beta-feature" evaluates to true
- **WHEN** the flags are evaluated in one bulk pass with person property `$feature_enrollment/beta-feature` set to <value>
- **THEN** "beta-feature" and "dependent" should both resolve to <value> without remote evaluation

Examples:
| value |
| true  |
| false |
