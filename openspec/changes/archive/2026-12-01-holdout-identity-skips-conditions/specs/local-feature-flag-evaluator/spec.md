## MODIFIED Requirements

### Requirement: Holdout membership uses backend-compatible bucketing

The evaluator SHALL clamp `exclusion_percentage` to the inclusive range 0–100 without truncating fractional percentages. A clamped value of 100 SHALL include every identifier without computing a hash. Otherwise membership SHALL use the inclusive comparison `hash <= percentage / 100`.

The hash SHALL be computed from the UTF-8 bytes of `holdout-<bucketing_value>` with no additional separator or salt: take the first 15 hexadecimal digits of the SHA-1 digest, interpret them as an unsigned integer, and divide by `0xFFFFFFFFFFFFFFF`. Neither the flag key nor holdout id participates in this hash. In particular, the ordinary dot-separated flag hash SHALL NOT be reused unchanged. The inclusive rule also applies at zero: an exact zero hash matches; a positive hash does not.

Holdouts SHALL use the flag-level bucketing identity: the person bucketing identifier (distinct id by default, or the required device id for device-bucketed flags), or the group key for flag-level group aggregation. Per-condition aggregation SHALL NOT change holdout membership. Missing required identity SHALL follow existing inconclusive/fallback rules rather than substituting an unrelated identity.

When a holdout needs a missing identity, the release conditions it skips SHALL NOT contribute causes that depend on the call, as for conditions skipped by the feature enrollment check. The flag SHALL report `missing_context`, unless a cause from the flag's own definition outranks it under the reason precedence (`experience_continuity`, `unsupported_definition`). The flag's own definition includes static causes in the skipped conditions that the evaluator finds without evaluating any filter, dependency, or cohort membership: an unsupported filter type or operator, a malformed target, or a dependency or cohort with no loaded definition. These SHALL still count. Causes that depend on the call, such as `unresolved_dependency` from a dependency or `missing_context` from a missing property, SHALL NOT count. The evaluator SHALL NOT evaluate the skipped conditions, or the flags they depend on, to find a reason. A 0% holdout needs no identity, so its release conditions are evaluated and contribute causes as usual.

#### Scenario: Partial membership matches the server rather than the dot-separated hash (@server)
- **GIVEN** an active flag has holdout id 727 with exclusion percentage 20 and otherwise selects "control"
- **WHEN** it is evaluated with person bucketing value "user-1"
- **THEN** the holdout hash should be approximately 0.17805599206573022
- **AND** the result should be "holdout-727"
- **WHEN** it is evaluated with person bucketing value "user-5"
- **THEN** the holdout hash should be approximately 0.6563813925994418
- **AND** the result should be "control"

#### Scenario: Percentage boundaries are inclusive and clamped (@server)
- **GIVEN** a holdout membership calculation with hash 0.125
- **WHEN** the exclusion percentage is 12.5
- **THEN** the identifier should be held out
- **WHEN** the exclusion percentage is 12.4, 0, or -10
- **THEN** the identifier should not be held out
- **WHEN** the exclusion percentage is 100 or 150
- **THEN** the identifier should be held out without computing a hash

#### Scenario: Flag-level group identity determines membership (@server)
- **GIVEN** an active group-aggregated flag has holdout id 727 with exclusion percentage 20
- **AND** its flag-level group key is "user-1" and the person's distinct id is "user-5"
- **WHEN** the flag is evaluated locally
- **THEN** the result should be "holdout-727" using the group key

#### Scenario: Device identity determines membership for device-bucketed flags (@server)
- **GIVEN** an active person flag uses device-id bucketing and holdout id 727 with exclusion percentage 20
- **AND** the device id is "user-1" and the distinct id is "user-5"
- **WHEN** the flag is evaluated locally
- **THEN** the result should be "holdout-727" using the device id

#### Scenario: Skipped release conditions don't contribute causes to a holdout without its identity (@server)
- **GIVEN** an active device-bucketed person flag "checkout" has holdout id 727 with exclusion percentage 20
- **AND** its only release condition requires flag "parent" to evaluate to true
- **AND** flag "parent" can't be resolved locally
- **WHEN** "checkout" is evaluated locally without a device id
- **THEN** local evaluation should be inconclusive
- **AND** the unresolved reason should be `missing_context`
- **AND** remote evaluation should remain eligible
- **WHEN** the holdout's exclusion percentage is 0 instead
- **THEN** the unresolved reason should be `unresolved_dependency`
- **WHEN** the release condition instead uses an operator the SDK does not recognize, with the holdout at 20
- **THEN** the unresolved reason should be `unsupported_definition`
