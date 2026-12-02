## MODIFIED Requirements

### Requirement: Per-condition aggregation selects property context and bucketing identity

A condition group MAY select its own aggregation with `aggregation_group_type_index`. When the field is absent from the condition, the evaluator SHALL inherit the flag-level aggregation for backwards compatibility. When the field is present with a null value, the condition SHALL explicitly use person aggregation. When it contains a group type index, the condition SHALL use that group aggregation even when it differs from the flag-level value.

Person conditions SHALL use person properties, and group conditions SHALL use properties for their selected group type. Cohort filters SHALL use person context, while flag-dependency filters SHALL use dependency results. All filters in the condition SHALL match before rollout is applied.

A filter with property type `group` that omits `group_type_index` SHALL read the group type of the condition's effective aggregation, as the flags service does. That group type's properties and its known-absent keys SHALL apply to the filter. A filter that sets `group_type_index` SHALL read that group type, and the known-absent keys of another group type SHALL NOT apply to it.

In a person-aggregated condition, a filter with property type `group` that omits `group_type_index` has no group type to read. The flags service matches it against no properties, so it reads every key as absent. The evaluator SHALL NOT match such a filter against person properties or the properties of any group, and SHALL make it inconclusive with the `unsupported_definition` cause, even when the key is listed as known absent. The flag falls back to remote evaluation, and the flags service decides the result.

The condition's effective aggregation SHALL choose the identifier for its rollout and multivariate hashes. A person-aggregated condition SHALL use the flag's person bucketing identifier (`distinct_id` by default or the required device id for device-bucketed flags). A group-aggregated condition SHALL use the selected group key and SHALL NOT switch to device-id bucketing. Variant assignment after a match SHALL use the same effective aggregation as that matching condition.

A condition whose effective aggregation is a group type with no usable key in the supplied groups SHALL NOT match, as the flags service skips it with the `NoGroupType` reason. A usable group key is a non-empty JSON string or a JSON number, as the flags service's `is_usable_group_key` defines it. An omitted group type, an empty string, JSON null, a boolean, an array, or an object SHALL count as no key. The evaluator SHALL check each condition against its own effective aggregation: a condition that sets `aggregation_group_type_index` uses that value (null means person), and a condition that omits it uses the flag-level aggregation. A skipped condition is a definitive non-match, not missing context, and the evaluator SHALL continue with the remaining conditions, so a person-aggregated condition still evaluates when the flag-level group has no usable key. The evaluator SHALL NOT resolve a flag as `false` from its flag-level aggregation alone. A flag SHALL resolve as `false` locally without remote fallback only when no condition matches and none is inconclusive. This applies the same way whether the flag is evaluated directly or as a dependency. A usable group key supplied without the group properties a condition needs is not a missing key: that case SHALL follow the inconclusive rules below.

A holdout is checked before the conditions and uses the flag-level bucketing identity. When a flag has a complete holdout whose clamped `exclusion_percentage` is above 0, and its flag-level aggregation is a group type with no usable key in the supplied groups, the evaluator SHALL report the flag inconclusive with the `missing_context` cause. Remote fallback SHALL remain eligible, and local-only evaluation SHALL leave the flag unresolved. The flags service hashes an empty identifier for that holdout and may return `holdout-<id>`, so a local `false` could disagree with it. The evaluator SHALL NOT compute a holdout hash for an unusable key. A flag without a holdout, with an exclusion percentage of 0, or with a usable flag-level group key SHALL be evaluated as described above.

If context required by one condition cannot be resolved locally, the evaluator SHALL apply the existing inconclusive/remote-fallback rules for that condition without preventing another independently evaluable condition from matching.

#### Scenario: An omitted condition aggregation inherits the legacy flag aggregation (@server)
- **GIVEN** a flag has flag-level aggregation for group type "company"
- **AND** its condition omits `aggregation_group_type_index`
- **AND** the condition requires company property "tier" equal to "enterprise"
- **WHEN** the flag is evaluated locally for company "acme" with company property "tier" equal to "enterprise"
- **THEN** the condition should match using the flag-level company aggregation

#### Scenario: Explicit person aggregation overrides a flag-level group aggregation (@server)
- **GIVEN** a flag has flag-level aggregation for group type "company"
- **AND** its condition sets `aggregation_group_type_index` to null
- **AND** the condition requires person property "plan" equal to "pro"
- **WHEN** the flag is evaluated locally with person property "plan" equal to "pro"
- **THEN** the condition should match using person context and person bucketing

#### Scenario: A person condition matches without the flag-level group key (@server)
- **GIVEN** flag "company-mixed" has flag-level aggregation for group type "company"
- **AND** its only condition sets `aggregation_group_type_index` to null and requires person property "plan" equal to "pro"
- **AND** person-aggregated flag "person-child" requires "company-mixed" to evaluate to true
- **WHEN** "company-mixed" is evaluated locally with person property "plan" equal to "pro" and without a "company" group
- **THEN** the local evaluation result should be true
- **AND** remote evaluation should not be required
- **WHEN** "person-child" is evaluated locally with the same inputs
- **THEN** "company-mixed" should evaluate to true
- **AND** the local evaluation result for "person-child" should be true
- **AND** remote evaluation should not be required

#### Scenario: A holdout without a usable flag-level group key is inconclusive (@server)
- **GIVEN** a group flag "company-beta" for group type "company" would return true with a usable group key
- **AND** it has holdout id 727 with exclusion percentage 50
- **WHEN** "company-beta" is evaluated locally without a "company" group
- **THEN** local evaluation should be inconclusive
- **AND** the unresolved reason should be `missing_context`
- **AND** remote evaluation should remain eligible

#### Scenario Outline: A holdout that needs no group key leaves a group flag unchanged (@server)
- **GIVEN** a group flag "company-beta" for group type "company" would return true with a usable group key
- **AND** it has holdout id 727 with exclusion percentage <percentage>
- **WHEN** "company-beta" is evaluated locally with group "company" set to <key>
- **THEN** the local evaluation result should be <result>
- **AND** remote evaluation should not be required

  | percentage | key | result | note |
  | 0 | an empty string | false | a 0% holdout needs no key, and the only condition is skipped |
  | 50 | the string "acme" | true | the holdout hash for "acme" is about 0.9269703562845474, above 0.5 |

#### Scenario: The matching condition selects the multivariate hash identity (@server)
- **GIVEN** a multivariate flag has a group-aggregated condition followed by a person-aggregated condition
- **AND** the group condition cannot be resolved from the supplied group context
- **AND** the person condition matches
- **AND** the person's bucketing identifier hashes to variant "control"
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be "control"
- **AND** variant assignment should use the person identifier from the matching condition rather than a group key

#### Scenario: Missing device id blocks only person-aggregated conditions (@server)
- **GIVEN** a device-bucketed flag has a person-aggregated condition followed by a group-aggregated condition
- **AND** no device id is supplied
- **AND** the required group key is supplied and the group condition matches
- **WHEN** the flag is evaluated locally
- **THEN** the group condition should determine the local evaluation result
- **AND** the person condition should not fall back to hashing the distinct id

#### Scenario: A group filter without a group type index reads the condition's group type (@server)
- **GIVEN** a flag has flag-level aggregation for group type "organization"
- **AND** its condition has a group property filter on "tier" that omits `group_type_index`
- **WHEN** the flag is evaluated locally for organization "acme" with group property "tier" set to "enterprise" and group property key "tier" listed as known absent for group type "organization"
- **THEN** the filter should treat "tier" as known absent for group type "organization"
- **AND** an `exact` "enterprise" filter should not match
- **AND** an `is_not_set` filter should match
- **AND** remote evaluation should not be required

#### Scenario: An index-less group filter follows the condition's aggregation over the flag's (@server)
- **GIVEN** a flag has flag-level aggregation for group type "project"
- **AND** its condition sets `aggregation_group_type_index` to group type "organization"
- **AND** the condition has a group property filter on "tier" that omits `group_type_index`
- **WHEN** the flag is evaluated locally for project "web" and organization "acme", both with group property "tier" set to "enterprise", and with group property key "tier" listed as known absent for group type "organization" only
- **THEN** the filter should treat "tier" as known absent for group type "organization"
- **AND** an `exact` "enterprise" filter should not match
- **AND** an `is_not_set` filter should match
- **AND** remote evaluation should not be required

#### Scenario: An index-less group filter in a person condition is inconclusive (@server)
- **GIVEN** a person-aggregated flag has a condition with a group property filter on "tier" that omits `group_type_index`
- **WHEN** the flag is evaluated locally for organization "acme" with person property "tier" and group property "tier" both set to "enterprise"
- **THEN** local evaluation should be inconclusive
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** the filter should not match against the person property or the organization property
- **AND** remote evaluation should remain eligible

#### Scenario: Known-absent keys do not resolve an index-less group filter in a person condition (@server)
- **GIVEN** a person-aggregated flag has a condition with a group property filter on "tier" that omits `group_type_index`
- **WHEN** the flag is evaluated locally for organization "acme" with person property key "tier" and group property key "tier" for group type "organization" listed as known absent
- **THEN** local evaluation should be inconclusive
- **AND** the unresolved reason should be `unsupported_definition`
- **AND** an `is_not_set` filter should not match locally
- **AND** remote evaluation should remain eligible

#### Scenario: A device-bucketed person flag without a device id is inconclusive (@server)
- **GIVEN** a device-bucketed flag has only person-aggregated conditions
- **WHEN** the flag is evaluated locally without a device id
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

