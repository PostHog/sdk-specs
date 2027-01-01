## MODIFIED Requirements

### Requirement: Group keys are rendered for bucketing like the flags service

A group key reaches the evaluator through an untyped map, so it is not necessarily a string. Before using the selected group key as a bucketing identifier, the evaluator SHALL render it with the same canonical representation the flags service uses for `hashed_identifier`: a JSON string contributes its unquoted contents, and a JSON number contributes its canonical JSON encoding, the same bytes the SDK would send to `/flags` for that key. A numeric group key SHALL therefore bucket identically whether the flag is evaluated locally or remotely. Where the host runtime collapses distinct numeric kinds, the limitation already described by the backend-compatible property-filter stringification requirement applies unchanged.

The untyped map also admits host values that are not JSON values at all, such as a UUID, a date or datetime, a database identifier, an enum member, a boxed string, or an arbitrary-precision integer. A flag read SHALL resolve each supplied group key to the JSON value that the SDK's own request serialization would send for that key in a `/flags` request, and SHALL classify and bucket that resolved value under this requirement. The resolution SHALL happen once per read and group type, not once per flag, and local evaluation, any remote evaluation request the same read sends, and the captured event SHALL all use the resolved value, so the three agree. A host value whose resolved JSON value is a non-empty string or a number is a usable group key, and `$group_key` conditions, group conditions in person-aggregated conditions, flag dependencies, and holdouts all read the resolved value. The evaluator SHALL NOT substitute the host's general-purpose string conversion, such as a locale or debug representation of a date, because that spelling can differ from the text the request carries and would bucket a local evaluation away from the flags service.

An empty string and a resolved group key of any other type, such as JSON null, a boolean, an array, or an object, are not usable group keys. A host value that the SDK's request serialization cannot carry at all is likewise not a usable group key. The evaluator SHALL treat the group as not supplied, as the per-condition aggregation requirement defines: a condition whose effective aggregation is that group type SHALL NOT match, the remaining conditions still evaluate, and a flag with a holdout that needs the key is inconclusive. The evaluator SHALL NOT render such a key with a host-specific spelling or use it as a bucketing identifier.

Scenarios that pass a JSON null, a boolean, an array, or an object as a group key are labeled `@json_group_keys_capable`. They apply only to an SDK whose API can pass such a value as a group key. Scenarios that pass a host value that is not a JSON value are labeled `@host_group_keys_capable`. They apply only to an SDK whose API can pass such a value as a group key and whose request serialization has a defined result for it.

An unusable group key SHALL NOT crash, panic, or raise out of any caller-facing surface that evaluates flags locally, including single-flag and bulk evaluation and a capture call that evaluates flags as a side effect.

#### Scenario: A numeric group key buckets like its decimal form (@server)
- **GIVEN** a group-aggregated flag with a partial rollout percentage
- **AND** group "company" is supplied with the number 42
- **WHEN** the flag is evaluated locally
- **THEN** the bucketing identifier should be "42"
- **AND** the local evaluation result should equal the result for group "company" supplied as the string "42"

#### Scenario: A numeric group key does not crash a capture that evaluates flags (@server)
- **GIVEN** local evaluation is enabled and a group-aggregated flag exists
- **AND** group "company" is supplied with the number 42
- **WHEN** an event is captured with feature flag evaluation enabled
- **THEN** the capture should complete without raising

#### Scenario Outline: An unusable group key counts as no group (@server)
- **GIVEN** a group flag "company-beta" for group type "company" that returns true with a usable group key
- **AND** group "company" is supplied with <key>
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be <result>
- **AND** no remote flag evaluation request should be made

  | key | result |
  | an empty string | false |
  | the string "acme" | true |

#### Scenario Outline: A non-string group key counts as no group (@server @json_group_keys_capable)
- **GIVEN** a group flag "company-beta" for group type "company" that returns true with a usable group key
- **AND** group "company" is supplied with <key>
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be false
- **AND** no remote flag evaluation request should be made

  | key |
  | JSON null |
  | the boolean true |
  | an array |
  | an object |

#### Scenario: A host value that a request carries as text is a usable group key (@server @host_group_keys_capable)
- **GIVEN** a group flag "company-beta" for group type "company" that returns true with a usable group key
- **AND** group "company" is supplied with a host value that a `/flags` request carries as the text "acme"
- **WHEN** the flag is evaluated locally
- **THEN** the bucketing identifier should be "acme"
- **AND** the local evaluation result should equal the result for group "company" supplied as the string "acme"
- **AND** no remote flag evaluation request should be made

#### Scenario: A host value a request cannot carry as a string or number counts as no group (@server @host_group_keys_capable)
- **GIVEN** a group flag "company-beta" for group type "company" that returns true with a usable group key
- **AND** group "company" is supplied with a host value whose request serialization is a JSON object
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be false
