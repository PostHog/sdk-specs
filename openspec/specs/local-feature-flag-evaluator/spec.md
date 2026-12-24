# Local Feature Flag Evaluator Specification

## Purpose

`local-feature-flag-evaluator` is the internal engine that computes feature-flag values from **locally available flag definitions and evaluation context**, without requiring a round trip to PostHog for every lookup.

It exists to:

- evaluate flags from cached/polled definitions
- resolve multivariate variants and payloads locally
- decide when local evaluation is impossible or inconclusive
- signal when the SDK must fall back to server-side evaluation

## Applicability

`both` — local evaluation exists in both client-style and server-style SDKs, though it is most prominent in server SDKs that poll feature-flag definitions and evaluate per request. Some client wrappers, such as Flutter, do not own a separate evaluator and instead delegate evaluation to underlying native/browser SDKs.

## Public signature(s)

No single public API.

Typical internal operations look like:

```ts
computeFlagLocally(flag, distinctId, context): FeatureFlagValue | throws Inconclusive
computeFlagAndPayloadLocally(flag, context): { value, payload }
evaluateAllFlags(context): { results, fallbackToRemote }
```

## Behavior

1. **Load local flag definitions first.** The evaluator needs a current in-memory set of feature-flag definitions, group-type mappings, cohort data, and payload definitions.
2. **Build an evaluation context.** Inputs commonly include:
   - `distinct_id`
   - groups
   - person properties
   - group properties
   - device id / bucketing value
   - dependency evaluation cache
3. **Short-circuit inactive flags.** A disabled config version 1 flag returns `false` locally, unless a condition filter without a usable `type` already made the flag inconclusive when it loaded. An inactive definition of another config version follows "The config version selects the evaluator".
4. **Handle group-scoped flags specially.** If the flag targets a group aggregation index, evaluate it against the matching group key/properties instead of person properties.
5. **Resolve bucketing value.** Use `distinct_id` by default, or `device_id` when the flag's bucketing mode requires it.
6. **Match flag conditions locally.** Evaluate property filters, rollout percentages, multivariate overrides, and dependency chains using local definitions. See the backend-compatible stringification, exact equality, and ASCII string-search requirements below for property-filter matching.
7. **Return either a boolean or variant string.** Multivariate flags resolve to a variant key; boolean flags resolve to `true` / `false`.
8. **Resolve payload from the chosen value.** Payload lookup uses the computed match value (or an explicitly supplied override match value in some SDKs).
9. **Signal fallback when local evaluation is impossible.** If required context is missing, a dependency cannot be resolved, a feature uses unsupported behavior (for example experience continuity / static cohorts), or the evaluator cannot reach a conclusive answer, it raises/returns an "inconclusive" / "requires server evaluation" signal.
10. **Allow higher layers to fall back to remote evaluation.** The evaluator itself should not silently invent results when the local state is insufficient.
11. **Allow wrapper SDKs to proxy evaluation into another SDK.** Some wrappers expose feature-flag getters without owning their own rule engine. Flutter's Dart layer forwards `isFeatureEnabled(...)`, `getFeatureFlag(...)`, `getFeatureFlagResult(...)`, and `reloadFeatureFlags()` to the underlying native/browser SDKs, so local-evaluation semantics and readiness remain owned by those platform SDKs rather than a separate Dart evaluator.

## State & lifecycle

### State read

- locally cached flag definitions
- group-type mapping
- local cohort data where available
- cached dependency evaluation results for the current computation
- optional device id / bucketing metadata

### State written

Usually none directly, except temporary evaluation-cache state created for the current evaluation pass.

### Lifecycle behavior

- Definitions are loaded/polled separately, then reused by this evaluator.
- The evaluator is invoked on each flag lookup or bulk local evaluation request.
- When definitions change, future evaluations use the new rules without changing caller APIs.
- Wrapper SDKs can inherit this lifecycle from another implementation instead of managing it directly. Flutter's `reloadFeatureFlags()` and flag-getter methods re-enter the native/browser SDKs for reload/evaluation work rather than advancing a separate Dart-owned evaluator lifecycle.

## Error handling

- Local evaluation should not crash application code.
- Unsupported or inconclusive cases are surfaced as dedicated "fall back to server" / "inconclusive" signals rather than generic crashes.
- Invalid user input or malformed flag definitions are often treated as inconclusive rather than returning a wrong result.
- Higher layers usually catch these signals and decide whether to return `undefined`, `false`, or fetch remotely.
- An unrecognized property-filter operator is one such inconclusive case — see "Unrecognized property-filter operators degrade to inconclusive" below.

## Concurrency & ordering guarantees

- A single local evaluation pass is deterministic for a fixed definition set and evaluation context.
- Dependency evaluation caches prevent infinite recursion and repeated work during one evaluation pass.
- Shared definition stores may be updated concurrently by pollers, so callers can observe old or new definitions depending on timing, but not a partially-mutated single flag evaluation result.

## Interactions

- **feature-flag-cache** supplies the local definitions/values/payload data that enable local evaluation.
- **get-feature-flag / get-feature-flag-result / is-feature-enabled** call into this evaluator before deciding whether to fall back to remote evaluation.
- **http-client** is used only when the evaluator reports that server evaluation is required or local evaluation is unavailable.
- **device-id-generator** may provide the device id used for device-based bucketing.
- **wrapper SDK surfaces** may proxy only part of the evaluation-context controls. Flutter forwards flag reads/reloads to the underlying SDKs but does not expose standalone Dart APIs for person/group local-override setters, so the effective local-evaluation context comes from the delegated platform SDK state rather than a separate Dart override layer.
## Requirements
### Requirement: Canonical local-feature-flag-evaluator behavior

The SDK SHALL implement the canonical `local-feature-flag-evaluator` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Evaluator returns true for a matching active boolean flag
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a flag "beta-ui" rolled out to distinct id "user-123"
- **WHEN** local feature flag "beta-ui" is evaluated for distinct id "user-123"
- **THEN** the local evaluation result should be true

#### Scenario: Evaluator returns a variant for a matching multivariate flag
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a multivariate flag "checkout" with variant "blue" for distinct id "user-123"
- **WHEN** local feature flag "checkout" is evaluated for distinct id "user-123"
- **THEN** the local evaluation result should be "blue"

#### Scenario: Evaluator resolves a flag whose only condition needs a missing group key as false
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** remote feature flag evaluation is enabled
- **AND** local feature flag definitions include a group flag "company-beta" returning true for group type "company"
- **WHEN** local feature flag "company-beta" is evaluated without a "company" group
- **THEN** the local evaluation result should be false
- **WHEN** get feature flag "company-beta" is called for distinct id "user-123"
- **THEN** no remote feature flag evaluation request should be sent for flag "company-beta"

#### Scenario: Evaluator signals remote fallback when required group properties are missing
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** remote feature flag evaluation is enabled
- **AND** local feature flag definitions include a group flag "company-beta" for group type "company" that requires company property "tier"
- **WHEN** local feature flag "company-beta" is evaluated for company "acme" without company properties
- **THEN** local evaluation should be inconclusive
- **WHEN** get feature flag "company-beta" is called for distinct id "user-123" and company "acme"
- **THEN** a remote feature flag evaluation request should be sent for flag "company-beta"

#### Scenario: Evaluator resolves payload from the matched value
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a multivariate flag "checkout" with variant "blue" and payload:
  | field | value |
  | copy  | new   |
- **WHEN** local feature flag "checkout" is evaluated for distinct id "user-123"
- **THEN** the local evaluation payload should include:
  | field | value |
  | copy  | new   |

### Requirement: is_set and is_not_set distinguish property presence from unavailable context

The local evaluator SHALL match an `is_set` property filter whenever the required evaluation property key is present. A property explicitly supplied with the platform's JSON null equivalent SHALL match `is_set`, because the key is present.

Boolean false, numeric zero, an empty string, and empty collections SHALL also count as set. Implementations SHALL test property membership and SHALL NOT use generic language truthiness or a non-null check to decide whether a property is set.

When the required property key is absent from caller-supplied local evaluation context, `is_set` SHALL remain inconclusive and defer to remote evaluation when remote fallback is enabled. Omission from request-time properties does not prove that the property is absent from PostHog's stored person or group properties.

The local evaluator SHALL definitively not match an `is_not_set` property filter whenever the required evaluation property key is present, including when its value is null or another falsey value. When the key is absent from caller-supplied local evaluation context, `is_not_set` SHALL remain inconclusive and SHALL NOT match solely because the key was omitted.

Caller-supplied property maps represent present values or unavailable context. They do not by themselves represent affirmative knowledge that a property is absent.

An SDK MAY accept a known-absence input: a set of person property keys, and for each group type a set of group property keys, that the caller knows are absent for this evaluation. A listed key is absent, not missing context. The listing SHALL take precedence over any value for the same key in the supplied person or group properties. For a listed key, `is_not_set` SHALL match and `is_set` SHALL NOT match, both without remote fallback. Other operators on a listed key follow the canonical operator inventory requirement.

A key that is omitted from the supplied properties and not listed SHALL remain inconclusive, as described above. Listing a key SHALL NOT affect any other key. Group keys are scoped to the named group type, so a key listed for one group type SHALL NOT apply to another.

#### Scenario: Explicit null matches is_set
- **GIVEN** local feature flag "profile-complete" matches person property "plan" with operator "is_set"
- **WHEN** the flag is evaluated locally with person property "plan" explicitly set to null
- **THEN** the local evaluation result should be true
- **AND** the SDK should not require remote fallback solely to interpret the explicit null value

#### Scenario: Other falsey present values match is_set
- **GIVEN** local feature flags use `is_set` filters for properties supplied as false, zero, an empty string, an empty list, and an empty object
- **WHEN** those flags are evaluated locally
- **THEN** each `is_set` property comparison should match

#### Scenario: Missing property context leaves is_set inconclusive
- **GIVEN** local feature flag "profile-complete" matches person property "plan" with operator "is_set"
- **WHEN** the flag is evaluated locally without a "plan" entry in the supplied person properties
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

#### Scenario: Explicit null does not match is_not_set
- **GIVEN** local feature flag "profile-incomplete" matches person property "plan" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with person property "plan" explicitly set to null
- **THEN** the local evaluation result should be false
- **AND** the SDK should not require remote fallback solely to interpret the explicit null value

#### Scenario: Other falsey present values do not match is_not_set
- **GIVEN** local feature flags use `is_not_set` filters for properties supplied as false, zero, an empty string, an empty list, and an empty object
- **WHEN** those flags are evaluated locally
- **THEN** each `is_not_set` property comparison should not match

#### Scenario: Listed known-absent key matches is_not_set
- **GIVEN** local feature flag "profile-incomplete" matches person property "plan" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with person property key "plan" listed as known absent and no "plan" entry in the supplied person properties
- **THEN** the local evaluation result should be true
- **AND** the SDK should not require remote fallback

#### Scenario: Listed known-absent key does not match is_set
- **GIVEN** local feature flag "profile-complete" matches person property "plan" with operator "is_set"
- **WHEN** the flag is evaluated locally with person property key "plan" listed as known absent
- **THEN** the local evaluation result should be false
- **AND** the SDK should not require remote fallback

#### Scenario: Listed known-absent key overrides a supplied value
- **GIVEN** local feature flag "profile-incomplete" matches person property "plan" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with person property "plan" set to "pro" and person property key "plan" listed as known absent
- **THEN** the local evaluation result should be true

#### Scenario: Group known-absent key applies only to its group type
- **GIVEN** local feature flag "org-incomplete" matches group property "tier" of group type "organization" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with group property key "tier" listed as known absent for group type "project" only
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

#### Scenario: Group known-absent key resolves for its own group type
- **GIVEN** local feature flag "org-incomplete" matches group property "tier" of group type "organization" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with group property key "tier" listed as known absent for group type "organization"
- **THEN** the local evaluation result should be true
- **AND** remote evaluation should not be required

#### Scenario: Cohort negation applies after the known-absent table
- **GIVEN** local feature flag "cohort-flag" requires membership in a dynamic cohort with one person property leaf that has operator `exact`, condition value "pro", and `negation` set to true
- **WHEN** the flag is evaluated locally with person property key "plan" listed as known absent
- **THEN** the local evaluation result should be true
- **AND** remote evaluation should not be required

#### Scenario: A flag dependency honors the known-absent listing
- **GIVEN** local feature flag "parent" matches person property "plan" with operator `is_not_set`
- **AND** local feature flag "child" has a `flag_evaluates_to` condition requiring flag "parent" to evaluate to true
- **WHEN** flag "child" is evaluated locally with person property key "plan" listed as known absent
- **THEN** the local evaluation result should be true
- **AND** remote evaluation should not be required

#### Scenario: Omitted key that is not listed stays inconclusive
- **GIVEN** local feature flag "profile-incomplete" matches person property "plan" with operator "is_not_set"
- **WHEN** the flag is evaluated locally with person property key "region" listed as known absent and no "plan" entry in the supplied person properties
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

#### Scenario: Missing property context leaves is_not_set inconclusive
- **GIVEN** local feature flag "profile-incomplete" matches person property "plan" with operator "is_not_set"
- **WHEN** the flag is evaluated locally without a "plan" entry in the supplied person properties
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

### Requirement: Remote fallback carries known-absent keys

When local evaluation falls back to the `/flags` endpoint and the evaluation had a known-absence input, the SDK SHALL send the same known-absent keys in the request body so that local and remote results agree. The SDK SHALL send `person_property_keys_known_absent` as an array of person property key strings. It SHALL send `group_property_keys_known_absent` as an object mapping a group type name to an array of group property key strings. An SDK SHALL omit a field, or send JSON null, when it has nothing to list.

The flags service treats both fields as optional. A missing or null field means nothing is listed, and requests without them behave as before. Each array holds at most 1000 strings, counted with duplicates and counted per group type for the group field. A field of the wrong type, or an array longer than that, returns HTTP 400 with a message that names the field. Group type names that the project does not have are ignored. A key that the flags service is told is absent is absent for that evaluation even when the request also supplies a value for it in `person_properties` or `group_properties`, and even when the service would otherwise use a stored value or a value it adds itself, such as GeoIP `$geoip_*` properties, `$initial_*` properties copied from a non-initial key, the `$os` and `$os_name` alias, `$group_key`, and `distinct_id`. The flags service ignores a listed person key that carries its person-metadata prefix (`__posthog_person_metadata__`), so known absence never hides a persons-table field such as `created_at`. An SDK forwards such a key unchanged and does not strip it. Operator results follow the canonical operator inventory requirement. Known absence does not change static or realtime cohort membership, which the service reads from stored tables.

An SDK SHALL NOT send a known-absence field that was not part of the caller's input. An SDK SHOULD validate the 1000-key limit before the request so the caller gets a local error instead of a failed fallback, and SHALL NOT silently truncate a list.

#### Scenario: Remote fallback sends the listed person keys
- **GIVEN** remote feature flag evaluation is enabled
- **AND** a local flag is inconclusive for another reason
- **WHEN** the flag is evaluated with person property key "plan" listed as known absent
- **THEN** the `/flags` request body should include `person_property_keys_known_absent` equal to `["plan"]`

#### Scenario: Remote fallback sends the listed group keys by group type
- **GIVEN** remote feature flag evaluation is enabled
- **AND** a local flag is inconclusive for another reason
- **WHEN** the flag is evaluated with group property key "tier" listed as known absent for group type "organization"
- **THEN** the `/flags` request body should include `group_property_keys_known_absent` equal to `{"organization": ["tier"]}`

#### Scenario: Requests without a known-absence input omit the fields
- **GIVEN** remote feature flag evaluation is enabled
- **WHEN** a flag is evaluated with no known-absent keys
- **THEN** each known-absence field in the `/flags` request body should be absent or null

### Requirement: Unrecognized property-filter operators degrade to inconclusive

The local evaluator SHALL treat any property-filter operator string it does not recognize as
inconclusive for that flag — deferring to remote evaluation for that flag only — rather than
raising an unhandled error. This includes, for example, a new server-side operator not yet
supported by that SDK's evaluator. This inconclusive signal SHALL NOT disable or interrupt local
evaluation of other flags in the same evaluation pass; only the flag using the unrecognized
operator falls back to remote evaluation.

This mirrors how other inconclusive conditions in this evaluator are scoped (for example a
missing required property), so that one flag definition using an operator ahead of a given
SDK's support does not take down local evaluation project-wide.

#### Scenario: An unrecognized operator defers only that flag to remote evaluation
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a flag "future-op-flag" matching person
  property "plan" with an operator this SDK version does not recognize
- **WHEN** local feature flag "future-op-flag" is evaluated for a person with property "plan"
  equal to "enterprise"
- **THEN** local evaluation should be inconclusive for "future-op-flag"

#### Scenario: Other flags keep evaluating locally despite one unrecognized operator
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a flag "future-op-flag" matching person
  property "plan" with an operator this SDK version does not recognize
- **AND** local feature flag definitions include a flag "beta-ui" rolled out to distinct id
  "user-123"
- **WHEN** local feature flag "future-op-flag" is evaluated for distinct id "user-123"
- **AND** local feature flag "beta-ui" is evaluated for distinct id "user-123"
- **THEN** local evaluation should be inconclusive for "future-op-flag"
- **AND** the local evaluation result for "beta-ui" should be true

### Requirement: Fractional rollout percentages

The local evaluator SHALL treat a flag condition group's `rollout_percentage` as a
floating-point number, not an integer. It MUST NOT truncate or round `rollout_percentage`
before comparing it against a distinct id's bucketing hash — truncating a fractional value such
as `0.1` toward zero (or rounding it) can move users into or out of the rollout bucket
incorrectly. An absent `rollout_percentage` SHALL be treated as an unbounded rollout (matches
every distinct id), and `0.0` / `100.0` SHALL behave as the exclusive lower and inclusive upper
bounds respectively, exactly as they did before any given SDK widened the field's numeric type.

#### Scenario: A fractional rollout percentage matches only the intended bucket
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a flag "fractional-rollout" with rollout
  percentage "0.1"
- **WHEN** local feature flag "fractional-rollout" is evaluated for a distinct id whose bucketing
  hash falls inside the 0.1% bucket
- **THEN** the local evaluation result should be true
- **WHEN** local feature flag "fractional-rollout" is evaluated for a distinct id whose bucketing
  hash falls outside the 0.1% bucket
- **THEN** the local evaluation result should be false

#### Scenario: Rollout percentage boundaries keep behaving after widening to a float
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include a flag "boundary-rollout" with rollout
  percentage "100.0"
- **WHEN** local feature flag "boundary-rollout" is evaluated for any distinct id
- **THEN** the local evaluation result should be true
- **GIVEN** local feature flag definitions include a flag "zero-rollout" with rollout
  percentage "0.0"
- **WHEN** local feature flag "zero-rollout" is evaluated for any distinct id
- **THEN** the local evaluation result should be false

### Requirement: Backend-compatible property-filter stringification

The local evaluator SHALL stringify operands before applying the `exact`, `is_not`, `icontains`, `not_icontains`, `starts_with`,
`not_starts_with`, `ends_with`, or `not_ends_with` operator, using the same canonical representation as the flags service. A JSON string SHALL contribute its unquoted contents. Every other JSON value SHALL use the canonical output of Rust `serde_json::Value::to_string()`.

The canonical representation SHALL use lowercase JSON booleans and null, compact arrays without optional whitespace, and compact objects whose keys are recursively sorted lexicographically. Numbers SHALL use `serde_json`'s canonical finite-number spelling. This includes preserving the integer-versus-floating-point distinction when the runtime retains it, preserving negative zero for a floating-point value, and using the same plain-decimal and exponent cutovers as the flags service. The boolean-filter and filter-array precedence specified below SHALL run before treating a filter array as one string value.

When a host runtime irreversibly collapses distinct JSON values before local evaluation receives them, such as integer `323` and floating-point `323.0`, the SDK MUST NOT invent the discarded numeric kind. An evaluator with a dedicated inconclusive result SHOULD use it for an ambiguous `exact` or `is_not` comparison so remote evaluation remains eligible. Otherwise the SDK SHALL use one deterministic, locale-independent representation and document the limitation.

#### Scenario: Integer and preserved floating-point values remain distinct

- **WHEN** an `exact` filter with string value `"323"` is evaluated against JSON integer property `323`
- **THEN** the local evaluation result should be true
- **WHEN** an `exact` filter with string value `"323.0"` is evaluated against a distinctly represented JSON floating-point property `323.0`
- **THEN** the local evaluation result should be true
- **AND** an `exact` filter with string value `"323"` should not match that floating-point property

#### Scenario: Composite values use compact sorted JSON

- **WHEN** an `exact` filter with string value `"[1,2]"` is evaluated against array property `[1, 2]`
- **THEN** the local evaluation result should be true
- **WHEN** an `exact` filter with string value `"{\"a\":2,\"b\":1}"` is evaluated against object property `{"b": 1, "a": 2}`
- **THEN** the local evaluation result should be true

#### Scenario Outline: Numbers use serde_json canonical spellings

- **WHEN** an `exact` filter with string value <string-value> is evaluated against numeric property <property>
- **THEN** the local evaluation result should be true

  | string-value | property |
  | `"-0.0"` | `-0.0` |
  | `"1e-7"` | `0.0000001` |
  | `"1e+16"` | `10000000000000000.0` |
  | `"0.00001"` | `0.00001` |
  | `"0.000099"` | `0.000099` |

#### Scenario: A collapsed host number is not reconstructed

- **GIVEN** the SDK runtime represents source JSON values `323` and `323.0` as the same host value
- **WHEN** that host value reaches local property matching
- **THEN** the evaluator should not guess whether the source value was an integer or floating-point number
- **AND** it should return inconclusive when its result model supports safe remote fallback
- **OR** it should use one documented deterministic representation when no inconclusive result exists

### Requirement: Backend boolean gate and Unicode-lowercase exact property filters

The local evaluator SHALL select `exact` and `is_not` semantics from the definition snapshot's top-level `property_matching_version`. Exactly the numeric version `2` SHALL select explicit matching. Missing version or `1` SHALL select the released flags service's legacy matching, not an SDK-specific historical algorithm. Other versions SHALL NOT activate v2; they SHALL use legacy matching unless the SDK already has a safe-inconclusive policy for unsupported versions. An ordinary older definition document SHALL NOT cause an exception. Individual flag `version`, the `/flags?v=2` response protocol, and `flag_evaluates_to` SHALL NOT select property matching semantics. Backward-compatible property-matching helpers called without a version SHALL default to legacy.

**Legacy (missing/1):** The evaluator SHALL first classify the complete filter value as boolean-like. JSON booleans and case-insensitive strings `"true"` and `"false"` are boolean-like. A JSON array is boolean-like when every element is recursively boolean-like. An empty array is therefore boolean-like because every element of an empty iterator satisfies the predicate.

In legacy mode, when the filter is boolean-like, the evaluator SHALL compare its aggregate truthiness with the property's aggregate truthiness before applying ordinary filter-array membership or stringification. A boolean is truthy according to its value. A string is truthy only when it case-insensitively equals `"true"`. An array is truthy when every element is recursively truthy, including an empty array. Every other JSON value is falsey. The property need not itself be boolean-like, so a false-like filter matches arbitrary falsey values such as `"banana"`, `0`, null, `{}`, and `""`.

In legacy mode, when the filter is not boolean-like and is an array, the evaluator SHALL independently stringify and full-Unicode-lowercase each array element. `exact` SHALL match when ANY element equals the stringified, full-Unicode-lowercased property value. In legacy mode, when the filter is neither boolean-like nor an array, the evaluator SHALL stringify and full-Unicode-lowercase the filter and property before comparing them. `is_not` SHALL be the logical negation of the complete exact result.

**Explicit (2):** A non-array filter SHALL be compared to the whole property using the canonical string representation and full Unicode lowercase. A nonempty filter array SHALL match when ANY independently stringified and full-Unicode-lowercased member equals the stringified and full-Unicode-lowercased whole property. The evaluator SHALL NOT apply aggregate boolean coercion, flatten a property array, or stringify the complete nonempty filter array as a single alternative. An empty filter array `[]` SHALL instead return the legacy recursive truthiness of the property in both modes. `is_not` SHALL negate the complete, conclusive `exact` result in both modes.

The existing canonical stringification and safe numeric-ambiguity fallback rules SHALL continue to apply; selecting v2 SHALL NOT discard a safe inconclusive result. Present JSON null SHALL NOT be treated as a missing property. This requirement does not expand SDK support for malformed or unsupported null filter values.

Full Unicode lowercase SHALL reproduce Rust `str::to_lowercase`, including context-sensitive and multi-code-point mappings. Implementations MUST NOT substitute ASCII-only lowercase, Unicode casefold/equivalence, accent removal, locale-sensitive comparison, simple Unicode lowercase, or a generic case-insensitive collation whose results differ from Rust lowercase-then-compare.

When the required property key is absent from caller-supplied local evaluation context and is not listed as known absent, both operators SHALL remain inconclusive and eligible for remote fallback. A key listed as known absent is not missing context: `exact` SHALL NOT match and `is_not` SHALL match, as defined by the canonical operator inventory requirement.

#### Scenario: A false-like filter uses aggregate truthiness

- **GIVEN** the definition snapshot omits `property_matching_version` or sets it to `1`
- **WHEN** an `exact` filter with value `false`, `"false"`, or `["false"]` is evaluated against property `"banana"`, `0`, null, `{}`, or `""`
- **THEN** the local evaluation result should be true
- **AND** the corresponding `is_not` filter should return false

#### Scenario: A boolean-like array takes precedence over ANY membership

- **GIVEN** the definition snapshot omits `property_matching_version` or sets it to `1`
- **WHEN** an `exact` filter with value `["true", "false"]` is evaluated against property `"true"`
- **THEN** the local evaluation result should be false
- **WHEN** the same filter is evaluated against property `"pro"`
- **THEN** the local evaluation result should be true

#### Scenario: An empty filter array is vacuously truthy

- **WHEN** an `exact` filter with value `[]` is evaluated against property `true`, `"true"`, `[]`, or `[true]`
- **THEN** the local evaluation result should be true
- **WHEN** the same filter is evaluated against property `"us"`, null, false, or `1`
- **THEN** the local evaluation result should be false
- **AND** `is_not` should return the logical inverse in every case

#### Scenario: A non-boolean-like array uses case-insensitive ANY membership

- **WHEN** an `exact` filter with value `["FREE", "PRO"]` is evaluated against property `"pro"`
- **THEN** the local evaluation result should be true
- **AND** the corresponding `is_not` filter should return false

#### Scenario: Unicode lowercase matches non-ASCII case variants

- **WHEN** an `exact` filter with value `"ä"` is evaluated against property `"Ä"`
- **THEN** the local evaluation result should be true

#### Scenario: Unicode casefold expansion is not exact lowercase equality

- **WHEN** an `exact` filter with value `"ss"` is evaluated against property `"ß"`
- **THEN** the local evaluation result should be false

#### Scenario: A single sigma does not equal final sigma

- **WHEN** an `exact` filter with value `"ς"` is evaluated against property `"Σ"`
- **THEN** the local evaluation result should be false

#### Scenario: Full lowercase applies contextual final sigma

- **WHEN** an `exact` filter with value `"οδος"` is evaluated against property `"ΟΔΟΣ"`
- **THEN** the local evaluation result should be true
- **WHEN** an `exact` filter with value `"οδοσ"` is evaluated against property `"ΟΔΟΣ"`
- **THEN** the local evaluation result should be false

#### Scenario: Full lowercase expands dotted capital I

- **WHEN** an `exact` filter with value `"i̇"` is evaluated against property `"İ"`
- **THEN** the local evaluation result should be true
- **WHEN** an `exact` filter with value `"i"` is evaluated against property `"İ"`
- **THEN** the local evaluation result should be false

#### Scenario: Missing equality property is inconclusive

- **WHEN** an `exact` or `is_not` filter is evaluated without its required property in the supplied context
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

#### Scenario: Six exact comparisons distinguish the selected matching mode

- **GIVEN** all property keys are present and operands retain their JSON kinds
- **WHEN** each comparison is evaluated with a missing version, version `1`, and version `2`
- **THEN** `exact` should return the following results
- **AND** `is_not` should return the logical complement of each result without remote fallback

  | filter | property | missing/1 | 2 |
  | --- | --- | --- | --- |
  | `false` | `"banana"` | true | false |
  | `false` | `0` | true | false |
  | `["true","false"]` | `"true"` | false | true |
  | `["true","false"]` | `"pro"` | true | false |
  | `[]` | `true` | true | true |
  | `[]` | `[]` | true | true |

#### Scenario: Explicit equality distinguishes falsey values and whole property arrays

- **WHEN** `exact` compares `false` with `"FALSE"`
- **THEN** it should match in both modes
- **WHEN** `exact` compares `false` with present null or `""`, or compares `true` with `[true]`
- **THEN** it should match in legacy mode and not match in v2
- **AND** `is_not` should return the complement in each case

#### Scenario: Empty filter truthiness is recursive in both modes

- **WHEN** `exact` compares `[]` with `[true,["TRUE",[]]]`
- **THEN** it should match in both modes
- **WHEN** the property is `[true,[false]]`, false, null, `0`, `1`, or `"banana"`
- **THEN** it should not match in either mode
- **AND** `is_not` should return the complement in each case

#### Scenario: Explicit array members normalize independently

- **GIVEN** the definition snapshot sets `property_matching_version` to `2`
- **WHEN** `exact` compares `["TrUe","FALSE"]` with either boolean, `[false,"PRO"]` with `"pro"`, or `[[true],"PRO"]` with `[true]`
- **THEN** it should match using independently normalized members
- **AND** `is_not` should not match

#### Scenario: Only exactly version 2 enables explicit matching

- **GIVEN** the definition snapshot sets `property_matching_version` to `0` or `3`
- **WHEN** `exact` compares `false` with `"banana"`
- **THEN** it should match using legacy semantics, or remain safely inconclusive under an existing unsupported-version policy
- **AND** it should not return the v2 no-match result or throw an exception

### Requirement: ASCII-lowercase string search property filters

The local evaluator SHALL implement `icontains`, `not_icontains`, `starts_with`, `not_starts_with`,
`ends_with`, and `not_ends_with` by stringifying both operands and lowercasing
only ASCII characters `A` through `Z`. It SHALL then apply the corresponding substring, prefix, or
suffix check. Each `not_*` operator SHALL be the logical negation of its positive operator for a
present, supported property value. These operators MUST NOT use Unicode lowercase, Unicode
casefold/equivalence, locale-sensitive comparison, or accent removal.

When the required property key is absent from caller-supplied local evaluation context and is not listed as known absent, these
operators SHALL remain inconclusive and eligible for remote fallback. A key listed as known absent is not missing context: the positive operators SHALL NOT match and each `not_*` operator SHALL match, as defined by the canonical operator inventory requirement.

#### Scenario: ASCII case variants match all positive search operators

- **WHEN** filters use ASCII case variants between their values and the supplied property
- **THEN** `icontains`, `starts_with`, and `ends_with` should perform case-insensitive matches
- **AND** their corresponding `not_*` operators should return the logical inverse

#### Scenario: Non-ASCII case variants do not match the ASCII family

- **WHEN** an `icontains` or `starts_with` filter with value `"ä"` is evaluated against property `"Äbc"`
- **THEN** the local evaluation result should be false
- **WHEN** an `ends_with` filter with value `"ä"` is evaluated against property `"bcÄ"`
- **THEN** the local evaluation result should be false
- **AND** the corresponding `not_*` operators should return true

#### Scenario: Missing string-search property is inconclusive

- **WHEN** any string-search operator is evaluated without its required property in the supplied context
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

### Requirement: Multi-contains string search uses ANY semantics

The local evaluator SHALL implement `icontains_multi` and `not_icontains_multi` with an array condition. It SHALL stringify the supplied property and each condition member with the backend-compatible representation, lowercase only ASCII characters `A` through `Z`, and compare each member as a substring. `icontains_multi` SHALL match when ANY member matches. `not_icontains_multi` SHALL be the logical inverse for a present, supported property value.

An empty condition array SHALL make `icontains_multi` false and `not_icontains_multi` true. When the required property key is absent from caller-supplied local evaluation context and is not listed as known absent, both operators SHALL remain inconclusive and eligible for remote fallback. A key listed as known absent is not missing context: `icontains_multi` SHALL NOT match and `not_icontains_multi` SHALL match, even when the condition array is empty.

#### Scenario Outline: Multi-contains evaluates each condition value

- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion match result should be <matches>

  | operator | condition | property | matches |
  | `icontains_multi` | `["enterprise", "PRO"]` | `"pro account"` | true |
  | `not_icontains_multi` | `["enterprise", "PRO"]` | `"pro account"` | false |
  | `icontains_multi` | `[]` | `"pro account"` | false |
  | `not_icontains_multi` | `[]` | `"pro account"` | true |
  | `icontains_multi` | `[2, {"a":1}]` | `"item 2"` | true |

### Requirement: Condition groups are selected as ordered alternatives

For feature-flag definitions that contain condition groups, the local evaluator SHALL evaluate the groups in their definition order. All property, cohort, and flag-dependency filters within one group SHALL be combined with logical AND. The groups themselves SHALL be alternatives: a group that does not match SHALL NOT prevent evaluation of the next group. A group with no filters SHALL proceed directly to its rollout gate.

After every filter in a group matches, the evaluator SHALL apply that group's `rollout_percentage`, defaulting an absent percentage to `100.0`. The first group whose filters match and whose rollout includes the effective bucketing identifier SHALL determine the flag value. The evaluator MUST NOT reorder groups to prioritize condition-level variant overrides.

For a matching multivariate condition, a condition-level `variant` SHALL be used only when it names one of the flag's defined variants. If the override is absent or invalid, the evaluator SHALL select a variant with the normal deterministic variant hash. A matching non-multivariate condition SHALL return `true`.

The flag-level `early_exit` selector SHALL default to `false`. When it is `true`, `early_exit` SHALL trigger only when every filter in the current group matched but that group's rollout excluded the effective bucketing identifier. Triggering `early_exit` SHALL stop condition evaluation: no later group SHALL be evaluated. If no earlier group was inconclusive, the evaluator SHALL return `false`, with no variant or payload. If an earlier group was inconclusive, the flag SHALL remain inconclusive rather than return `false`, so remote evaluation stays eligible. A property, cohort, or dependency mismatch SHALL continue to the next group and SHALL NOT trigger `early_exit`. A locally inconclusive group SHALL also not itself trigger `early_exit`; the evaluator SHALL continue so another independently evaluable group can match. If no later group matches and at least one group was inconclusive, the flag SHALL remain inconclusive even when other groups definitively do not match.

#### Scenario: The first matching condition wins without variant-priority sorting (@server)
- **GIVEN** a multivariate flag has a first condition that matches person property "plan" equal to "pro" with no variant override
- **AND** the same flag has a later catch-all condition overriding the variant to "test"
- **AND** the evaluated distinct id hashes to variant "control" under normal variant assignment
- **WHEN** the flag is evaluated locally for a person whose "plan" is "pro"
- **THEN** the local evaluation result should be "control"
- **AND** the later "test" override should not reorder or replace the first matching condition

#### Scenario: Filters are ANDed within a condition and conditions are ORed (@server)
- **GIVEN** a flag's first condition requires person property "plan" equal to "pro" and person property "region" equal to "us"
- **AND** its second condition requires only person property "plan" equal to "pro"
- **WHEN** the flag is evaluated locally with person properties "plan" equal to "pro" and "region" equal to "eu"
- **THEN** the first condition should not match
- **AND** the local evaluation result should be true from the second condition

#### Scenario: Early exit stops after a targeted rollout exclusion (@server)
- **GIVEN** a flag has `early_exit` enabled
- **AND** its first condition matches person property "plan" equal to "pro" with rollout percentage `0.0`
- **AND** its second condition is a catch-all with rollout percentage `100.0`
- **WHEN** the flag is evaluated locally with person property "plan" equal to "pro"
- **THEN** the local evaluation result should be false
- **AND** the result should not include a variant or payload
- **AND** the second condition should not be evaluated as a match

#### Scenario: Disabled early exit allows a later condition to match (@server)
- **GIVEN** a flag omits `early_exit` or sets it to false
- **AND** its first condition matches person property "plan" equal to "pro" with rollout percentage `0.0`
- **AND** its second condition is a catch-all with rollout percentage `100.0`
- **WHEN** the flag is evaluated locally with person property "plan" equal to "pro"
- **THEN** the local evaluation result should be true from the second condition

#### Scenario: Early exit does not stop after a property mismatch (@server)
- **GIVEN** a flag has `early_exit` enabled
- **AND** its first condition requires person property "plan" equal to "enterprise" with rollout percentage `0.0`
- **AND** its second condition is a catch-all with rollout percentage `100.0`
- **WHEN** the flag is evaluated locally with person property "plan" equal to "pro"
- **THEN** the first condition should be treated as a property mismatch rather than a rollout exclusion
- **AND** the local evaluation result should be true from the second condition

#### Scenario: Early exit does not stop after an inconclusive condition (@server)
- **GIVEN** a flag has `early_exit` enabled
- **AND** its first group-aggregated condition has an available group key but missing required group properties and rollout percentage `0.0`
- **AND** its second person-aggregated condition matches person property "plan" equal to "pro" with rollout percentage `100.0`
- **WHEN** the flag is evaluated locally with person property "plan" equal to "pro"
- **THEN** the first condition should remain inconclusive and should not trigger `early_exit`
- **AND** the local evaluation result should be true from the second condition

#### Scenario: Early exit after an inconclusive condition stops evaluation and stays inconclusive (@server)
- **GIVEN** a flag has `early_exit` enabled
- **AND** its first condition requires person property "plan" equal to "pro" with rollout percentage `0.0`
- **AND** its second condition matches person property "region" equal to "US" with rollout percentage `0.0`
- **AND** its third condition is a catch-all with rollout percentage `100.0`
- **WHEN** the flag is evaluated locally with person property "region" equal to "US" and no "plan" property
- **THEN** the first condition should remain inconclusive
- **AND** the second condition should trigger `early_exit`
- **AND** the third condition should not be evaluated as a match
- **AND** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible

#### Scenario: Inconclusive state is preserved when no later condition matches (@server)
- **GIVEN** a flag's first condition cannot be resolved from the supplied local context
- **AND** every later condition definitively does not match
- **WHEN** the flag is evaluated locally
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible

#### Scenario: A valid condition variant override wins (@server)
- **GIVEN** a multivariate flag defines variants "control" and "test"
- **AND** its first matching condition specifies variant override "test"
- **AND** the evaluated distinct id hashes to variant "control" under normal variant assignment
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be "test"

#### Scenario: An invalid condition variant override falls back to deterministic assignment (@server)
- **GIVEN** a multivariate flag defines variants "control" and "test"
- **AND** its first matching condition specifies variant override "unknown"
- **AND** the evaluated distinct id hashes to variant "control" under normal variant assignment
- **WHEN** the flag is evaluated locally
- **THEN** the local evaluation result should be "control"

### Requirement: Every filter in a condition is checked

The property, cohort, and flag-dependency filters within one condition group have no defined order and are combined with logical AND. When a filter is inconclusive, the evaluator SHALL continue checking that condition's remaining filters rather than stopping at the first inconclusive one.

A filter that definitively does not match SHALL make the whole condition a definitive no-match, even when an earlier filter in the same condition was inconclusive: an ANDed condition cannot match whatever the unresolved filter would have resolved to. The condition SHALL be inconclusive only when at least one filter was inconclusive and no filter definitively failed.

A condition ruled out this way SHALL behave like any other condition mismatch. Evaluation SHALL continue with the next condition group, the inconclusive state of the ruled-out condition SHALL NOT make the flag inconclusive by itself, and the mismatch SHALL NOT trigger `early_exit`. When several filters in a condition are inconclusive, the unresolved-reason precedence in `evaluate-flags` (**Snapshot unresolved flag reporting**) SHALL select the reported reason.

#### Scenario: A later filter that does not match rules out a condition with missing context (@server)
- **GIVEN** a flag's only condition requires person property "plan" equal to "pro" and person property "region" equal to "US"
- **AND** remote feature flag evaluation is enabled
- **WHEN** the flag is evaluated locally with person property "region" equal to "EU" and no "plan" property
- **THEN** the condition should be a definitive no-match
- **AND** the local evaluation result should be false
- **AND** local evaluation should not be inconclusive

#### Scenario: A condition stays inconclusive when every checkable filter matches (@server)
- **GIVEN** a flag's only condition requires person property "plan" equal to "pro" and person property "region" equal to "US"
- **AND** remote feature flag evaluation is enabled
- **WHEN** the flag is evaluated locally with person property "region" equal to "US" and no "plan" property
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible

#### Scenario: A ruled-out condition does not keep the flag inconclusive (@server)
- **GIVEN** a flag's first condition requires person property "plan" equal to "pro" and person property "region" equal to "US"
- **AND** its second condition requires person property "region" equal to "APAC"
- **AND** remote feature flag evaluation is enabled
- **WHEN** the flag is evaluated locally with person property "region" equal to "EU" and no "plan" property
- **THEN** the first condition should be a definitive no-match
- **AND** the local evaluation result should be false
- **AND** local evaluation should not be inconclusive

#### Scenario: A ruled-out condition lets a later condition trigger early exit (@server)
- **GIVEN** a flag has `early_exit` enabled
- **AND** its first condition requires person property "plan" equal to "pro" and person property "region" equal to "US"
- **AND** its second condition matches person property "region" equal to "EU" with rollout percentage `0.0`
- **AND** remote feature flag evaluation is enabled
- **WHEN** the flag is evaluated locally with person property "region" equal to "EU" and no "plan" property
- **THEN** the first condition should be a definitive no-match
- **AND** the second condition should trigger `early_exit`
- **AND** the local evaluation result should be false
- **AND** local evaluation should not be inconclusive

### Requirement: Per-condition aggregation selects property context and bucketing identity

A condition group MAY select its own aggregation with `aggregation_group_type_index`. When the field is absent from the condition, the evaluator SHALL inherit the flag-level aggregation for backwards compatibility. When the field is present with a null value, the condition SHALL explicitly use person aggregation. When it contains a group type index, the condition SHALL use that group aggregation even when it differs from the flag-level value.

Person conditions SHALL use person properties, and group conditions SHALL use properties for their selected group type. Cohort filters SHALL use person context, while flag-dependency filters SHALL use dependency results. All filters in the condition SHALL match before rollout is applied.

A filter with property type `group` that omits `group_type_index` SHALL read the group type of the condition's effective aggregation, as the flags service does. That group type's properties and its known-absent keys SHALL apply to the filter. A filter that sets `group_type_index` SHALL read that group type, and the known-absent keys of another group type SHALL NOT apply to it.

In a person-aggregated condition, a filter with property type `group` that omits `group_type_index` has no group type to read. The flags service matches it against no properties, so it reads every key as absent. The evaluator SHALL NOT match such a filter against person properties or the properties of any group, and SHALL make it inconclusive with the `unsupported_definition` cause, even when the key is listed as known absent. The flag falls back to remote evaluation, and the flags service decides the result.

The condition's effective aggregation SHALL choose the identifier for its rollout and multivariate hashes. A person-aggregated condition SHALL use the flag's person bucketing identifier (`distinct_id` by default or the required device id for device-bucketed flags).

When a device-bucketed flag is evaluated without a device id, a person-aggregated condition SHALL be inconclusive with the `missing_context` cause only when the bucketing hash decides its outcome, as the flags service's `condition_needs_bucketing_hash` defines it. A condition needs the hash when its rollout percentage is below 100, or when it pins no variant of the flag and the first multivariate variant with a rollout percentage above 0 has less than 100. A pinned variant that names no variant of the flag counts as no pin. A single reachable variant below 100 still needs the hash, since hashes past its share map to no variant. A condition that doesn't need the hash SHALL be evaluated locally. The evaluator SHALL NOT let a hash of the distinct id or an empty string decide the condition in place of the device id, and SHALL treat an empty device id as missing. A holdout that needs the device id still applies first: a device-bucketed flag with a holdout whose clamped `exclusion_percentage` is above 0 and below 100 is inconclusive with `missing_context` without a device id before any condition is evaluated, even when no condition needs the hash (see Holdout membership).

A group-aggregated condition SHALL use the selected group key and SHALL NOT switch to device-id bucketing. Variant assignment after a match SHALL use the same effective aggregation as that matching condition.

A condition whose effective aggregation is a group type with no usable key in the supplied groups SHALL NOT match, as the flags service skips it with the `NoGroupType` reason. A usable group key is a non-empty JSON string or a JSON number, as the flags service's `is_usable_group_key` defines it. An omitted group type, an empty string, JSON null, a boolean, an array, or an object SHALL count as no key. The evaluator SHALL check each condition against its own effective aggregation: a condition that sets `aggregation_group_type_index` uses that value (null means person), and a condition that omits it uses the flag-level aggregation. A skipped condition is a definitive non-match, not missing context, and the evaluator SHALL continue with the remaining conditions, so a person-aggregated condition still evaluates when the flag-level group has no usable key. The evaluator SHALL NOT resolve a flag as `false` from its flag-level aggregation alone. A flag SHALL resolve as `false` locally without remote fallback only when no condition matches and none is inconclusive. This applies the same way whether the flag is evaluated directly or as a dependency. A usable group key supplied without the group properties a condition needs is not a missing key: that case SHALL follow the inconclusive rules below.

A holdout is checked before the conditions and uses the flag-level bucketing identity. When a flag has a complete holdout whose clamped `exclusion_percentage` is above 0, and its flag-level aggregation is a group type with no usable key in the supplied groups, the evaluator SHALL report the flag inconclusive with the `missing_context` cause. Remote fallback SHALL remain eligible, and local-only evaluation SHALL leave the flag unresolved. The flags service hashes an empty identifier for that holdout and may return `holdout-<id>`, so a local `false` could disagree with it. The evaluator SHALL NOT compute a holdout hash for an unusable key. A flag without a holdout, with an exclusion percentage of 0, or with a usable flag-level group key SHALL be evaluated as described above.

A `group` filter whose `group_type_index` differs from the condition's effective aggregation, including any `group` filter with an index in a person-aggregated condition, SHALL read the properties and known-absent keys of the group type that index names, as the flags service does. When the group type mapping has no entry for that index, the filter has no properties to read. If the request has group context, the filter SHALL NOT match. Without group context, the filter SHALL read an empty property map, so every key is absent: `is_not_set` and the named negative operators match and every other operator doesn't, as in the known-absent table, without remote fallback. When the index is mapped but the supplied groups have no usable key for that group type, the filter SHALL read the supplied properties for that group type, or none, as complete, so a key missing from them is absent and resolves by the known-absent table. When the group type has a usable key, a key that is neither supplied nor listed stays inconclusive, as for any group filter. Group context means a usable key in the supplied groups, or a supplied group property other than a `$group_key` whose value is not a usable key. The flags service adds each supplied group key to the group's properties as `$group_key`, so an SDK that injects `$group_key` SHALL ignore an injected value that is not a usable key when it decides group context.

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
- **GIVEN** a device-bucketed flag has a person-aggregated condition with a partial rollout followed by a group-aggregated condition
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

#### Scenario Outline: A group filter of another group type reads that group type (@server)
- **GIVEN** a flag has flag-level aggregation for group type "organization"
- **AND** its condition has a group property filter on "tier" with `group_type_index` set to group type "project" and operator <operator>
- **WHEN** the flag is evaluated locally for organization "acme" with organization property "tier" set to "enterprise" and <project-context>
- **THEN** the local evaluation result should be <result>
- **AND** remote evaluation should not be required

  | operator | project-context | result |
  | `is_not_set` | project "web" with group property key "tier" listed as known absent for group type "project" | true |
  | `exact` "pro" | project "web" with group property "tier" set to "pro" | true |
  | `is_not_set` | no project group key | true |
  | `exact` "enterprise" | no project group key | false |
  | `exact` "pro" | project group property "tier" set to "pro" and no project group key | true |

#### Scenario: A group filter of another group type with a group key and no properties is inconclusive (@server)
- **GIVEN** a flag has flag-level aggregation for group type "organization"
- **AND** its condition has a group property filter on "tier" with `group_type_index` set to group type "project" and operator `is_not_set`
- **WHEN** the flag is evaluated locally for organization "acme" and project "web" without project properties or a project listing
- **THEN** local evaluation should be inconclusive
- **AND** the unresolved reason should be `missing_context`
- **AND** remote evaluation should remain eligible

#### Scenario Outline: A group filter with an unmapped group type index (@server)
- **GIVEN** a person-aggregated flag has a condition with a group property filter on "tier" whose `group_type_index` has no entry in the group type mapping, and operator <operator>
- **WHEN** the flag is evaluated locally <group-context>
- **THEN** the local evaluation result should be <result>
- **AND** remote evaluation should not be required

  | operator | group-context | result |
  | `is_not_set` | for organization "acme" | false |
  | `is_not_set` | without groups or group properties | true |
  | `exact` "enterprise" | without groups or group properties | false |
  | `is_not_set` | with organization property "tier" set to "enterprise" and no group keys | false |
  | `is_not_set` | with an empty-string organization group key and no group properties | true |

#### Scenario: A device-bucketed person flag without a device id is inconclusive (@server)
- **GIVEN** a device-bucketed flag has only person-aggregated conditions with a partial rollout
- **WHEN** the flag is evaluated locally without a device id
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

#### Scenario: A device-bucketed condition the hash doesn't decide resolves without a device id (@server)
- **GIVEN** a device-bucketed flag has only person-aggregated conditions
- **AND** its matching condition has <condition>
- **WHEN** the flag is evaluated locally without a device id
- **THEN** the local evaluation result should be <result>
- **AND** remote evaluation should not be required

  | condition | result |
  | a 100% rollout and no variants | true |
  | a 100% rollout and a pinned variant "test" of a 50/50 split | "test" |
  | a 100% rollout and variants where "test" has 100% | "test" |

#### Scenario: A device-bucketed condition the hash decides stays inconclusive without a device id (@server)
- **GIVEN** a device-bucketed flag has only person-aggregated conditions
- **AND** its matching condition has <condition>
- **WHEN** the flag is evaluated locally without a device id
- **THEN** local evaluation should be inconclusive
- **AND** remote evaluation should remain eligible when enabled

  | condition |
  | a 100% rollout and an unpinned 50/50 split |
  | a 100% rollout and a single variant "test" with 50% |
  | a 100% rollout and a pinned variant "missing" of a 50/50 split |

#### Scenario: A device-bucketed condition whose filters don't match is false without a device id (@server)
- **GIVEN** a device-bucketed flag's only condition has a 50% rollout and requires person property "plan" equal to "pro"
- **WHEN** the flag is evaluated locally with person property "plan" equal to "free" and without a device id
- **THEN** the local evaluation result should be false
- **AND** remote evaluation should not be required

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

### Requirement: Property matching criteria use a canonical operator inventory and result model

For an ordinary person or group property criterion, the local evaluator SHALL compare the supplied property value as the left operand with the condition value as the right operand: `property operator condition`. An omitted or null operator SHALL default to `exact`.

The canonical operator inventory SHALL be scoped as follows:

| Scope | Operators |
| --- | --- |
| Ordinary property equality and presence | `exact`, `is_not`, `is_set`, `is_not_set` |
| Ordinary property strings | `icontains`, `not_icontains`, `icontains_multi`, `not_icontains_multi`, `starts_with`, `not_starts_with`, `ends_with`, `not_ends_with`, `regex`, `not_regex` |
| Ordinary property numeric ordering | `gt`, `gte`, `lt`, `lte`; legacy aliases `min` and `max` normalize to `gte` and `lte` |
| Ordinary property dates | `is_date_exact`, `is_date_after`, `is_date_before` |
| Ordinary property semantic versions | `semver_eq`, `semver_neq`, `semver_gt`, `semver_gte`, `semver_lt`, `semver_lte`, `semver_tilde`, `semver_caret`, `semver_wildcard` |
| Dynamic-cohort property leaves only | `between`, `not_between` |
| Cohort membership only | `in`, `not_in` |
| Flag dependency only | `flag_evaluates_to` |

The existing presence-operator requirement SHALL govern `is_set` and `is_not_set`, and the existing dependency-filter requirement SHALL govern `flag_evaluates_to`.

Because caller-supplied local property maps are partial context, an absent required property key that is not listed as known absent SHALL make that criterion inconclusive for every ordinary property operator, including named negative operators. A value-requiring operator whose condition value is omitted SHALL be inconclusive. An operator that is unknown or invalid for the criterion type SHALL be inconclusive for only the affected flag.

A required property key listed as known absent is not missing context. The evaluator SHALL NOT parse, compile, or validate a present condition value for a known-absent key, so an invalid pattern or a malformed numeric, date, or version operand does not change the result. This matches the flags service, which removes a listed key before matching and decides each operator from its missing-value branch before it reads the condition value. Except for the two cases after the table, the criterion SHALL be definitive, without remote fallback, and SHALL use these results:

| Operator | Result for a known-absent key |
| --- | --- |
| `is_not_set` | match |
| `is_not`, `not_icontains`, `not_starts_with`, `not_ends_with`, `not_icontains_multi`, `not_regex`, `not_between` | match |
| `is_set` | no match |
| every other operator, including `exact`, `icontains`, `icontains_multi`, `starts_with`, `ends_with`, `regex`, `gt`, `gte`, `lt`, `lte`, `between`, all `semver_*` operators including `semver_neq`, and the `is_date_*` operators | no match |

Two cases SHALL stay inconclusive even for a known-absent key:

- A value-requiring operator whose condition value is omitted or JSON null. The flags service reads a null condition value as omitted and returns no match. The spec keeps an omitted condition value inconclusive for a present key too, so the flag falls back to remote evaluation, which returns that result.
- A `between` or `not_between` criterion with a malformed range. The flags service validates the range before its missing-value branch, so it doesn't resolve the criterion from the key's absence either.

Known absence SHALL NOT change cohort membership read from stored static or realtime cohorts, SHALL NOT affect holdouts, which read no properties, and SHALL apply to a flag dependency because the dependency evaluates with the same listing. A dynamic-cohort property leaf SHALL use the table above before applying its `negation`.

The known-absent table SHALL apply only to an operator the SDK implements locally. An inventory operator that the SDK does not implement locally SHALL make the flag inconclusive with the `unsupported_definition` cause, even when the key is listed as known absent. The SDK SHALL check operator support before it applies the table, so the flag falls back to remote evaluation and the flags service decides the result.

When both operands are available but the property value cannot be interpreted by the selected operator, the criterion SHALL be a definitive no-match. The one exception is `not_between`, which matches a property value that does not convert to a number, as the numeric criteria requirement defines. A malformed condition value SHALL be inconclusive unless an operator-family requirement explicitly defines a safe result. Apart from that `not_between` exception and the known-absent table above, a named negative operator SHALL negate only a valid comparison; it MUST NOT convert an invalid pattern, invalid numeric/date/version operand, or inconclusive criterion into a match. Implementations MUST NOT expose parser or matcher exceptions to application code.

#### Scenario Outline: Omitted and null operators default to exact (@server)
- **GIVEN** a local condition uses <operator-state> for its property operator
- **AND** its condition value is `"PRO"`
- **WHEN** it is evaluated against supplied property value `"pro"`
- **THEN** it should match using `exact`

  | operator-state |
  | an omitted operator |
  | an explicit JSON null operator |

#### Scenario Outline: Unavailable or malformed criteria preserve the correct result state (@server)
- **GIVEN** a local condition has operator <operator> and condition value <condition>
- **WHEN** it is evaluated with <property-context>
- **THEN** the criterion result should be <result>

  | operator | condition | property-context | result |
  | `exact` | `"pro"` | the required key omitted | inconclusive |
  | `is_not` | `"pro"` | the required key omitted | inconclusive |
  | `is_not_set` | omitted | the required key omitted from partial local context | inconclusive |
  | `exact` | `"pro"` | the required key listed as known absent | false |
  | `is_not` | `"pro"` | the required key listed as known absent | true |
  | `not_icontains` | `"pro"` | the required key listed as known absent | true |
  | `icontains` | `"pro"` | the required key listed as known absent | false |
  | `gt` | `"10"` | the required key listed as known absent | false |
  | `semver_neq` | `"1.2.3"` | the required key listed as known absent | false |
  | `is_date_before` | `"2025-01-01T10:00:00Z"` | the required key listed as known absent | false |
  | `not_regex` | `"["` | the required key listed as known absent | true |
  | `regex` | `"["` | the required key listed as known absent | false |
  | `gt` | `"not-a-number"` | the required key listed as known absent | false |
  | `semver_gt` | `"not-a-version"` | the required key listed as known absent | false |
  | `is_date_after` | `"not-a-date"` | the required key listed as known absent | false |
  | `is_not` | omitted | the required key listed as known absent | inconclusive |
  | `is_not` | JSON null | the required key listed as known absent | inconclusive |
  | `not_between` | `[10]` | the required key listed as known absent | inconclusive |
  | `exact` | omitted | property value `"pro"` present | inconclusive |
  | `future_operator` | `"pro"` | property value `"pro"` present | inconclusive |
  | `gt` | `"10"` | property value `"not-a-number"` present | false |
  | `gt` | `"not-a-number"` | property value `10` present | inconclusive |

#### Scenario: An operator the SDK does not implement falls back before known absence (@server)
- **GIVEN** a local condition has operator `not_between` and condition value `[1, 2]`
- **AND** the SDK does not implement `not_between` locally
- **WHEN** it is evaluated with the required key listed as known absent
- **THEN** the flag should remain unresolved with reason `unsupported_definition`
- **AND** the criterion should not resolve from the known-absent table

### Requirement: Regular-expression criteria perform safe case-sensitive search

For `regex` and `not_regex`, the condition SHALL be a string pattern. The evaluator SHALL stringify the supplied property using the compact JSON rules defined for equality. Matching SHALL be case-sensitive unless the pattern enables case-insensitive behavior, and SHALL search the input without adding implicit anchors. An empty pattern therefore matches every present property value. `not_regex` SHALL negate only a successfully compiled and executed search result.

An unescaped `^` SHALL anchor at the start of the whole input and an unescaped `$` SHALL anchor at its end, unless the pattern itself enables multiline behavior. A trailing line feed SHALL NOT be exempt from the end anchor: `^foo$` SHALL NOT match `"foo\n"`. An SDK whose regex engine applies a different default SHALL translate the anchor or defer the criterion rather than return the engine's divergent result.

A syntactically invalid pattern SHALL produce a definitive no-match for both `regex` and `not_regex`. Syntax unsupported by an SDK's regex engine, or a regex execution failure, SHALL be inconclusive for that flag and MUST NOT become a match through `not_regex` or cohort negation. Regex matching MUST NOT throw into application code. Where an SDK's engine classifies a construct as valid that the flags service rejects, or the reverse, the SDK SHALL defer the criterion instead of returning the definitive no-match.

Local regex matching SHALL be limited to a portable subset on which the SDK's regex engine agrees with the flags service. When the pattern or the stringified input falls outside that subset, the criterion SHALL be inconclusive **even when the local engine would return a definitive result**, and the SDK SHALL use remote evaluation where remote fallback is permitted. Divergence classes that SHALL fall outside the subset include:

- non-ASCII patterns, or non-ASCII inputs matched by shorthand classes such as `\d`, `\w`, and `\s` or by Unicode property escapes such as `\p{L}`, whose membership differs between engines;
- word boundaries `\b` and `\B` outside a character class, which can exhaust the service's bounded backtracking budget on short inputs — `[\b]` as a backspace literal stays in the subset;
- quantified assertions, nested or orphan-group quantification, and oversized repeat counts, whose evaluation can exceed the service's step budget or the SDK's own resource limits;
- constructs only one engine compiles, such as lookarounds, backreferences, class set operations, and engine-specific boundary escapes.

A deferral under this requirement carries the same guarantees as an unsupported-syntax deferral: it MUST NOT become a match through `not_regex` or cohort negation, and local-only evaluation SHALL remain unresolved rather than substituting a guessed boolean. The subset is deliberately conservative — patterns and inputs that would in fact have agreed MAY still defer, at the cost of more remote flag requests and more unresolved local-only results. SDKs SHALL NOT trade that cost for a locally computed boolean that the service would contradict. These rules are a portability contract, not a claim of complete equivalence across every Unicode version, compiler limit, or resource budget.

Portable acceptance vectors SHALL use syntax shared by the target SDK engines. Engine-specific constructs require remote fallback when the SDK cannot evaluate them.

These pattern rules, including the portable-subset deferral, apply only when the property key is present. For a key listed as known absent, `regex` SHALL be a definitive no-match and `not_regex` SHALL be a definitive match, and the evaluator SHALL NOT compile the pattern, so an invalid, unsupported, engine-specific, or engine-divergent pattern does not change the result, as the canonical operator inventory requirement defines.

#### Scenario Outline: Regex criteria search safely without implicit flags or anchors (@server)
- **GIVEN** a local property condition with operator <operator> and pattern <pattern>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion match result should be <matches>

  | operator | pattern | property | matches |
  | `regex` | `"example\\.com"` | `"admin@example.com"` | true |
  | `regex` | `"^example"` | `"admin@example.com"` | false |
  | `regex` | `"EXAMPLE"` | `"admin@example.com"` | false |
  | `not_regex` | `"example\\.org"` | `"admin@example.com"` | true |
  | `regex` | `"["` | `"admin@example.com"` | false |
  | `not_regex` | `"["` | `"admin@example.com"` | false |
  | `regex` | `""` | `"admin@example.com"` | true |
  | `not_regex` | `""` | `"admin@example.com"` | false |
  | `regex` | `"\\[1,2\\]"` | `[1,2]` | true |
  | `regex` | `"^foo$"` | `"foo\n"` | false |
  | `not_regex` | `"^foo$"` | `"foo\n"` | true |

#### Scenario: Unsupported regex execution is inconclusive (@server)
- **GIVEN** a pattern uses syntax unsupported by the SDK regex engine
- **WHEN** the pattern is evaluated with `regex` or `not_regex`
- **THEN** local evaluation should be inconclusive for that flag
- **AND** neither a negative operator nor cohort negation should turn the failure into a match

#### Scenario Outline: Engine-divergent regex evaluation defers to the service (@server)
- **GIVEN** a local property condition with operator <operator> and pattern <pattern>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** local evaluation should be inconclusive for that flag
- **AND** the SDK should request remote evaluation when remote fallback is permitted
- **AND** local-only evaluation should remain unresolved rather than returning a definitive result
- **AND** neither a negative operator nor cohort negation should turn the deferral into a match

  | operator | pattern | property |
  | `regex` | `"^\\d+$"` | `"١٢٣"` |
  | `not_regex` | `"^\\d+$"` | `"١٢٣"` |
  | `regex` | `"^\\p{L}+$"` | `"café"` |
  | `regex` | `"^a\\b$"` | `"a"` |
  | `regex` | `"^(a+)+$"` | `"aaaaaaaaaaaaaaaaaaaaaaaaaaa\n"` |

#### Scenario: Portable ASCII regex criteria stay local (@server)
- **GIVEN** a local property condition with operator `regex` and pattern `"example\\.com"`
- **WHEN** it is evaluated against supplied property value `"admin@example.com"`
- **THEN** the criterion match result should be true
- **AND** no remote flag evaluation request should be sent

#### Scenario: A known-absent key resolves regex criteria without compiling the pattern (@server)
- **GIVEN** a local condition uses pattern syntax unsupported by the SDK regex engine
- **WHEN** it is evaluated with the required key listed as known absent
- **THEN** `regex` should not match and `not_regex` should match
- **AND** the SDK should not require remote fallback

### Requirement: Numeric criteria use complete finite binary64 comparisons

For `gt`, `gte`, `lt`, and `lte`, the condition SHALL be a string matching the complete decimal grammar `[+-]?(digits[.digits*]?|.digits+)([eE][+-]?digits+)?`, where `digits` means one or more ASCII decimal digits and `digits*` means zero or more. The supplied property MAY be a JSON number or a string matching the same grammar. The evaluator SHALL convert both operands to finite IEEE-754 binary64 values and compare them in `property operator condition` order. No whitespace is trimmed. Partial parses such as `"10px"`, padded strings such as `" 10 "`, non-finite values, null, booleans, arrays, and objects SHALL NOT be accepted. The evaluator MUST NOT fall back to lexicographic or arbitrary-precision decimal comparison.

The legacy wire alias `min` SHALL behave as `gte`, and `max` SHALL behave as `lte`.

For these four operators, a present property that cannot be converted to a finite number SHALL be a definitive no-match. An invalid condition number SHALL be inconclusive. For a key listed as known absent, these four operators SHALL be a definitive no-match, and the evaluator SHALL NOT parse the condition number, so an invalid condition number does not change the result, as the canonical operator inventory requirement defines. Binary64 rounding is observable for values that cannot be represented exactly.

For dynamic-cohort property leaves, `between` SHALL accept exactly two numeric or numeric-string bounds `[low, high]`, require `low <= high`, and match inclusively at both bounds. A bound MAY be infinite, such as `"-inf"` or `"inf"`. A condition value that is not a two-element array, or that has a nonnumeric bound, a NaN bound, or `low > high`, is a malformed range. A malformed condition range SHALL be inconclusive before applying any cohort leaf `negation`, even when the key is listed as known absent.

The range operators follow HogQL, which reads a property value that does not convert to a number as NULL. For these operators, a property string converts to a number when it matches the decimal grammar of the numeric ordering operators or is `inf`, `infinity`, or `nan` in any letter case with an optional sign. A supplied property that is null, a boolean, an array, an object, or a string that does not convert SHALL NOT match `between` and SHALL match `not_between`. A property that converts to NaN SHALL match neither operator. A property that converts to positive or negative infinity SHALL compare as that infinity. An absent property key follows the missing-context rule of the operator inventory: it is inconclusive unless the key is listed as known absent.

#### Scenario Outline: Numeric ordering uses complete finite binary64 semantics (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `gt` | `"9"` | `"10"` | true |
  | `gte` | `"10"` | `"10.0"` | true |
  | `lt` | `"10"` | `9` | true |
  | `lte` | `"10"` | `11` | false |
  | `min` | `"10"` | `10` | true |
  | `max` | `"10"` | `11` | false |
  | `gt` | `"9"` | `"10px"` | false |
  | `gt` | `"9"` | `" 10 "` | false |
  | `gt` | `"9"` | `"NaN"` | false |
  | `lt` | `"9"` | `"Infinity"` | false |
  | `gt` | `" 9 "` | `10` | inconclusive |

#### Scenario Outline: Dynamic-cohort ranges are inclusive and validate both bounds (@server)
- **GIVEN** a dynamic-cohort property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `between` | `[10, 20]` | `10` | true |
  | `between` | `["10", "20"]` | `20` | true |
  | `between` | `[10, 20]` | `21` | false |
  | `not_between` | `[10, 20]` | `21` | true |
  | `between` | `[10, 20]` | `"not-a-number"` | false |
  | `not_between` | `[10, 20]` | `"not-a-number"` | true |
  | `not_between` | `[10, 20]` | `null` | true |
  | `between` | `[10, 20]` | `"NaN"` | false |
  | `not_between` | `[10, 20]` | `"NaN"` | false |
  | `between` | `[10, 20]` | `"inf"` | false |
  | `not_between` | `[10, 20]` | `"inf"` | true |
  | `between` | `["-inf", "inf"]` | `0` | true |
  | `between` | `[20, 10]` | `15` | inconclusive |
  | `not_between` | `[10]` | `15` | inconclusive |
  | `between` | `["NaN", 20]` | `15` | inconclusive |

#### Scenario: Cohort negation does not invert a malformed range (@server)
- **GIVEN** a dynamic cohort leaf has condition `between [1,2,3]`
- **AND** the leaf sets `negation` to true
- **WHEN** it is evaluated against property `2`
- **THEN** the cohort leaf should be inconclusive
- **AND** negation should not turn it into a match

### Requirement: Date criteria compare normalized instants in the effective timezone

For `is_date_exact`, `is_date_after`, and `is_date_before`, the evaluator SHALL parse the supplied property and condition as instants and compare them in `property operator condition` order. Exact SHALL require equal instants; before and after SHALL be strict.

The portable absolute-date grammar SHALL include RFC 3339 values with `Z` or a numeric offset, `YYYY-MM-DD`, and naive `YYYY-MM-DD[ T]HH:MM[:SS[.fraction]]`. Explicit offsets SHALL be honored. Date-only and naive values SHALL use the project/team timezone when available to the evaluator and UTC otherwise. An implementation accepting an additional naive format SHALL interpret it in the effective timezone rather than silently using UTC.

A property MAY represent integral Unix seconds as a finite JSON integer or complete unpadded integer string. Fractional and non-finite values, booleans, arrays, and objects are outside this contract and SHALL NOT be interpreted as dates.

A relative condition SHALL consist of an optional leading `-`, an integer from `0` through `9999`, and one lowercase unit: `h`, `d`, `w`, `m`, or `y`. Both unsigned and minus-prefixed forms select a lookback. The evaluator SHALL convert its current instant to the effective timezone, subtract on the naive local wall clock, and convert the result back to an instant. Hours, days, and weeks therefore preserve wall-clock subtraction across offset changes rather than guaranteeing a fixed elapsed duration.

On a fall-back overlap, the evaluator SHALL choose the earlier of the two matching instants. If subtraction or naive parsing lands in a spring-forward gap, the criterion SHALL be inconclusive. Month and year lookbacks SHALL subtract one unit at a time, preserving the current local time and clamping after every step. Consequently, a two-month lookback from March 31 can retain February's clamped day in January. Acceptance tests SHALL inject both a fixed clock and an effective timezone.

A present property that is outside the accepted grammar SHALL be a definitive no-match. An omitted, non-string, invalid, or locally uninterpretable condition SHALL be inconclusive. For a key listed as known absent, the date operators SHALL be a definitive no-match, and the evaluator SHALL NOT parse a present condition, so an invalid or locally uninterpretable condition does not change the result, as the canonical operator inventory requirement defines.

#### Scenario Outline: Date criteria normalize offsets and preserve strict boundaries (@server)
- **GIVEN** the local evaluator clock is fixed at `2025-01-08T00:00:00Z`
- **AND** the effective timezone is `UTC`
- **AND** a local property condition has operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `is_date_exact` | `"2025-01-01T10:00:00Z"` | `"2025-01-01T12:00:00+02:00"` | true |
  | `is_date_after` | `"2025-01-01T10:00:00Z"` | `"2025-01-01T10:00:01Z"` | true |
  | `is_date_after` | `"2025-01-01T10:00:00Z"` | `"2025-01-01T10:00:00Z"` | false |
  | `is_date_before` | `"2025-01-01T10:00:00Z"` | `"2025-01-01T09:59:59Z"` | true |
  | `is_date_exact` | `"2025-01-01T10:00"` | `"2025-01-01 10:00:00"` | true |
  | `is_date_exact` | `"2025-01-01T10:00:00Z"` | `1735725600` | true |
  | `is_date_exact` | `"2025-01-01T10:00:00Z"` | `"1735725600"` | true |
  | `is_date_before` | `"2025-01-01T10:00:00Z"` | `"not-a-date"` | false |
  | `is_date_before` | `"not-a-date"` | `"2025-01-01T10:00:00Z"` | inconclusive |

#### Scenario: Naive dates use the team timezone (@server)
- **GIVEN** the effective timezone is `America/Los_Angeles`
- **AND** an `is_date_after` condition has value `"2024-06-01"`
- **WHEN** it is evaluated against property `"2024-06-01T03:00:00Z"`
- **THEN** the criterion should not match

#### Scenario Outline: Relative dates use local wall-clock lookbacks (@server)
- **GIVEN** the effective timezone is `UTC`
- **AND** the local evaluator clock is fixed at <clock>
- **AND** an `is_date_exact` condition has value <condition>
- **WHEN** it is evaluated against property <property>
- **THEN** the criterion result should be <result>

  | clock | condition | property | result |
  | `2025-01-08T00:00:00Z` | `"-1h"` | `"2025-01-07T23:00:00Z"` | true |
  | `2025-01-08T00:00:00Z` | `"1d"` | `"2025-01-07T00:00:00Z"` | true |
  | `2025-01-08T00:00:00Z` | `"-1w"` | `"2025-01-01T00:00:00Z"` | true |
  | `2025-03-31T12:00:00Z` | `"2m"` | `"2025-01-28T12:00:00Z"` | true |
  | `2025-01-08T00:00:00Z` | `"-1y"` | `"2024-01-08T00:00:00Z"` | true |
  | `2025-01-08T00:00:00Z` | `"10000d"` | `"2025-01-01T00:00:00Z"` | inconclusive |

#### Scenario Outline: Relative dates define DST overlap and gap behavior (@server)
- **GIVEN** the effective timezone is `America/Los_Angeles`
- **AND** the local evaluator clock is fixed at <clock>
- **AND** an `is_date_exact` condition has value <condition>
- **WHEN** it is evaluated against property <property>
- **THEN** the criterion result should be <result>

  | clock | condition | property | result |
  | `2024-11-03T10:30:00Z` | `"1h"` | `"2024-11-03T08:30:00Z"` | true |
  | `2024-03-10T10:30:00Z` | `"1h"` | `"2024-03-10T09:30:00Z"` | inconclusive |

### Requirement: Semantic-version criteria use consistent normalization and range matching

For direct `semver_eq`, `semver_neq`, `semver_gt`, `semver_gte`, `semver_lt`, and `semver_lte`, the evaluator SHALL stringify each JSON operand, remove one lowercase `v` prefix only when it is the first character, then trim surrounding whitespace. It SHALL pad an omitted minor or patch component with zero and strip leading zeros from all-numeric core components before parsing. Thus `v1.02`, `v 1.02`, and ` 1.02 ` normalize to `1.2.0`, while ` v1.02 ` is invalid because prefix removal occurs before trimming. JSON numeric properties such as `1` and `1.2` are runtime-compatible and normalize to `1.0.0` and `1.2.0`.

Core components SHALL be unsigned 64-bit integers. More than three core components, an empty prerelease suffix such as `1.2.3-`, and other invalid SemVer syntax SHALL be rejected. Prerelease identifiers SHALL use standard SemVer precedence. Direct equality SHALL distinguish versions whose build metadata differs. Direct ordering SHALL compare dot-separated build identifiers lexicographically, comparing numeric identifiers numerically and sorting them before nonnumeric identifiers. Range matching SHALL ignore build metadata.

For `semver_tilde` and `semver_caret`, the evaluator SHALL normalize and pad the condition to a complete version before applying the corresponding range. Consequently `~1` behaves as `~1.0.0`, and `^0` behaves as `^0.0.0`. For `semver_wildcard`, it SHALL strip leading zeros from numeric components without padding and accept `*`, `x`, or `X` as wildcard tokens. Supported spellings include `*`, `x`, `X`, `1.*`, `1.*.*`, and `1.2.*`; an interior wildcard such as `1.*.3` is invalid. A condition without a wildcard token, such as `1.2`, uses caret semantics.

A prerelease property SHALL satisfy a range only when the range contains a prerelease comparator with the same major, minor, and patch tuple. An invalid property version SHALL be a definitive no-match for every semantic-version operator, including `semver_neq`; an omitted or invalid condition version or range SHALL be inconclusive. For a key listed as known absent, every semantic-version operator SHALL be a definitive no-match, and the evaluator SHALL NOT parse a present condition version or range, so an invalid one does not change the result, as the canonical operator inventory requirement defines.

#### Scenario Outline: Direct semantic-version comparison uses normalized total ordering (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `semver_eq` | `"1.2.0"` | `"v1.02"` | true |
  | `semver_eq` | `"1.2.0"` | `"v 1.02"` | true |
  | `semver_eq` | `"1.2.0"` | `" v1.02 "` | false |
  | `semver_eq` | `"1.2.0"` | `1.2` | true |
  | `semver_neq` | `"1.2.0"` | `"1.2.1"` | true |
  | `semver_gt` | `"1.2.3-beta.1"` | `"1.2.3"` | true |
  | `semver_gte` | `"1.2.3"` | `"1.2.3"` | true |
  | `semver_eq` | `"1.2.3"` | `"1.2.3+build.7"` | false |
  | `semver_gt` | `"1.2.3+build.1"` | `"1.2.3+build.2"` | true |
  | `semver_lt` | `"2.0.0"` | `"1.9.9"` | true |
  | `semver_lte` | `"1.2.3"` | `"1.2.4"` | false |
  | `semver_neq` | `"1.2.3"` | `"not-a-version"` | false |
  | `semver_eq` | `"1.2.3"` | `"1.2.3.4"` | false |
  | `semver_eq` | `"1.2.3-"` | `"1.2.3"` | inconclusive |

#### Scenario Outline: Semantic-version ranges use consistent boundaries (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion result should be <result>

  | operator | condition | property | result |
  | `semver_tilde` | `"1.2.3"` | `"1.2.9"` | true |
  | `semver_tilde` | `"1.2.3"` | `"1.3.0"` | false |
  | `semver_tilde` | `"1"` | `"1.1.0"` | false |
  | `semver_caret` | `"1.2.3"` | `"1.9.9"` | true |
  | `semver_caret` | `"1.2.3"` | `"2.0.0"` | false |
  | `semver_caret` | `"0.2.3"` | `"0.3.0"` | false |
  | `semver_caret` | `"0"` | `"0.0.1"` | false |
  | `semver_caret` | `"0.0.0"` | `"0.0.1"` | false |
  | `semver_tilde` | `"1.2.0"` | `1.2` | true |
  | `semver_tilde` | `"1.2.3+build.7"` | `"1.2.4+other"` | true |
  | `semver_wildcard` | `"1.2.*"` | `"1.2.99"` | true |
  | `semver_wildcard` | `"1.2.*"` | `"1.3.0"` | false |
  | `semver_wildcard` | `"1.*.*"` | `"1.9.0"` | true |
  | `semver_wildcard` | `"1.2"` | `"1.9.0"` | true |
  | `semver_wildcard` | `"1.*.3"` | `"1.2.3"` | inconclusive |
  | `semver_tilde` | `"not-a-range"` | `"1.2.3"` | inconclusive |

#### Scenario Outline: Semantic-version ranges apply prerelease admission (@server)
- **GIVEN** a local property condition with operator <operator> and condition value <condition>
- **WHEN** it is evaluated against supplied property value <property>
- **THEN** the criterion match result should be <matches>

  | operator | condition | property | matches |
  | `semver_tilde` | `"1.2.3"` | `"1.2.4-beta.1"` | false |
  | `semver_caret` | `"1.2.3"` | `"1.3.0-beta.1"` | false |
  | `semver_wildcard` | `"1.2.*"` | `"1.2.4-beta.1"` | false |
  | `semver_tilde` | `"1.2.3-beta.1"` | `"1.2.3-beta.2"` | true |
  | `semver_tilde` | `"1.2.3-beta.1"` | `"1.2.4-beta.1"` | false |

### Requirement: Specialized cohort matching preserves scope and inconclusive state

A criterion with property type `cohort` SHALL use `in` by default when its operator is omitted. `in` SHALL match a definitive referenced membership result; `not_in` SHALL negate only a definitive result. A static cohort with cached local membership is therefore conclusive. A static cohort definition without membership data, a missing dynamic definition, a dependency cycle, or unavailable required context SHALL be inconclusive and MUST NOT be represented as membership false merely to evaluate `not_in`.

Dynamic cohort groups SHALL recursively apply three-valued composition. `OR` returns true when any child is true, false when every child is false, and inconclusive otherwise. `AND` and its legacy wire alias `property` return false when any child is false, true when every child is true, and inconclusive otherwise. An empty `OR` is false; an empty `AND` or `property` group is true.

A leaf's `negation` field SHALL invert only a definitive match/no-match result. It MUST NOT convert an inconclusive or invalid leaf into a match. Unsupported or malformed cohort criteria SHALL be inconclusive and MUST NOT throw into application code. The cohort-only `between` and `not_between` operators SHALL use the numeric-range semantics defined above.

Implementations SHALL detect cohort cycles and bound recursion. A definition beyond an implementation's safe recursion bound MAY become inconclusive, but MUST NOT be silently truncated or crash application code.

#### Scenario Outline: Cohort membership operators compare definitive membership (@server)
- **GIVEN** a local condition references cohort `42` with operator <operator>
- **AND** cohort `42` has a definitive local membership result <membership>
- **WHEN** the condition is evaluated locally
- **THEN** the criterion match result should be <matches>

  | operator | membership | matches |
  | omitted | true | true |
  | `in` | false | false |
  | `not_in` | true | false |
  | `not_in` | false | true |

#### Scenario Outline: Unavailable membership remains inconclusive for both polarities (@server)
- **GIVEN** a local condition references cohort `42` with operator <operator>
- **AND** cohort membership is unavailable because <reason>
- **WHEN** the condition is evaluated locally
- **THEN** the criterion should be inconclusive
- **AND** remote evaluation should remain eligible

  | operator | reason |
  | `in` | the static cohort has no cached membership |
  | `not_in` | the static cohort has no cached membership |
  | `not_in` | the dynamic cohort definition is missing |
  | `not_in` | the cohort dependency graph contains a cycle |

#### Scenario Outline: Dynamic cohort groups use three-valued composition (@server)
- **GIVEN** a dynamic cohort group combines child results <children> with group type <group-type>
- **WHEN** the group is evaluated locally
- **THEN** the group result should be <result>

  | group-type | children | result |
  | `OR` | true and inconclusive | true |
  | `OR` | false and inconclusive | inconclusive |
  | `AND` | false and inconclusive | false |
  | `AND` | true and inconclusive | inconclusive |
  | `property` | true and true | true |
  | `OR` | no children | false |
  | `AND` | no children | true |

#### Scenario: Negation does not turn an inconclusive cohort leaf into a match (@server)
- **GIVEN** a dynamic cohort contains a negated leaf whose required person property is unavailable locally
- **WHEN** a feature flag depending on that cohort is evaluated locally
- **THEN** the cohort criterion should be inconclusive
- **AND** the negation should not turn it into a match
- **AND** remote evaluation should remain eligible

#### Scenario Outline: Malformed cohort structures are inconclusive (@server)
- **GIVEN** a referenced dynamic cohort contains <malformation>
- **AND** the outer membership operator is `not_in`
- **WHEN** the cohort condition is evaluated locally
- **THEN** the cohort condition should be inconclusive
- **AND** `not_in` should not turn the failure into a match

  | malformation |
  | a known leaf type missing its required key |
  | unknown group type `XOR` |

### Requirement: A stable definition snapshot selects matching throughout local evaluation

The local evaluator SHALL capture the definitions and their matching version as one stable snapshot for an evaluation pass. The same version SHALL govern person conditions, group conditions, property leaves at every recursive dynamic-cohort level, and property comparisons while evaluating flag dependencies. Simple and full-result APIs, single and bulk evaluation, and supported asynchronous or blocking wrappers SHALL use the same snapshot semantics. A concurrently replaced snapshot SHALL NOT change the matching algorithm halfway through one pass. Cached local evaluation results, including dependency results, SHALL NOT survive a version-only change unless they are isolated by snapshot/version.

The separate `flag_evaluates_to` comparison of evaluated boolean/variant values SHALL remain unchanged. Property matching version changes the evaluation of a referenced flag's property rules, not the meaning of the dependency operator.

These requirements apply to SDKs that actually evaluate local rule definitions (or delegate to such an evaluator). Reading previously evaluated remote flag values, including mobile/browser value caches and wrapper getters, SHALL NOT itself count as local-rule evaluation or demonstrate conformance.

#### Scenario: Person group and recursive cohort properties share the version

- **GIVEN** a snapshot contains a person condition, a company group condition with group mapping `0` to `company`, and a dynamic cohort with an AND group referencing another cohort whose OR group contains a person-property leaf
- **AND** each property leaf compares its present property with filter `false` using `exact`
- **WHEN** all relevant properties are `"banana"` and group key `acme` is supplied
- **THEN** all three flags should evaluate to true for missing/1 and false for 2 without remote fallback
- **AND** replacing all three equality operators with `is_not` should complement every result

#### Scenario: Dependency evaluation inherits matching but not boolean comparison coercion

- **GIVEN** flag `source` has a person property `exact false` condition and flag `dependent` requires `source` to evaluate to boolean true
- **WHEN** the property is `"banana"`
- **THEN** both flags should be true for missing/1 and false for 2
- **AND** a dependency expecting boolean true should still match a referenced multivariate variant string in either mode

#### Scenario: A concurrent reload does not mix matching versions

- **GIVEN** a bulk evaluation has captured a version-1 definition snapshot
- **WHEN** a version-2 snapshot replaces it before a recursive cohort or dependency is evaluated
- **THEN** every comparison in the in-flight pass should still use version 1
- **AND** the next evaluation pass should use version 2, without reusing version-1 cached results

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

### Requirement: Unavailable enrollment context remains inconclusive

For an active flag without experience continuity, when `filters.feature_enrollment` is true and the enrollment property is absent from the caller's local person-property context and is not listed as known absent, the evaluator SHALL report inconclusive rather than treating the person as opted out or continuing through holdouts and release conditions. Omitted caller properties do not establish absence from stored person properties. When the person property key `$feature_enrollment/<flag key>` is listed as known absent, the enrollment property is not missing context. The evaluator SHALL treat the person as not enrolled, SHALL NOT report `missing_context`, and SHALL continue through holdouts and release conditions as for any person without the enrollment property. The listing SHALL take precedence over a supplied value for the same key. Existing remote fallback SHALL remain eligible; local-only evaluation SHALL make no remote request and SHALL preserve the public API's unresolved-result behavior. For a snapshot API exposing unresolved reasons, missing enrollment context SHALL contribute the `missing_context` cause, and inability to resolve a dependency on that enrollment flag SHALL contribute `unresolved_dependency`. Holdouts and release conditions skipped by the enrollment check SHALL NOT contribute unresolved causes. The existing unresolved-reason precedence SHALL apply only among applicable causes; it SHALL NOT require inspecting skipped targeting to find a higher-priority reason.

Enrollment SHALL always use person properties, including when a downloaded definition uses group aggregation. When the evaluator supports retaining person context for that definition, it SHALL evaluate enrollment before requiring a group key or group properties; a missing person enrollment property SHALL contribute `missing_context`. An evaluator whose implementation cannot retain person context for that group-aggregated definition SHALL report inconclusive with the `unsupported_definition` cause rather than interpreting group properties as person enrollment. Existing reason precedence and remote-fallback/local-only rules SHALL still apply. Group aggregation alone SHALL NOT make enrollment unsupported. This does not require accepting group-based flags through the early-access feature creation API.

#### Scenario: Missing enrollment context falls back despite matching targeting (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and a release condition matching everyone
- **AND** no enrollment property is supplied locally
- **AND** the flags service returns false for the person's stored enrollment
- **WHEN** the public flag getter evaluates "beta-feature" with remote fallback enabled
- **THEN** a remote evaluation request should be made
- **AND** the returned flag value should be false

#### Scenario: Listed known-absent enrollment key resolves locally (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and a release condition matching everyone
- **AND** person property key `$feature_enrollment/beta-feature` is listed as known absent
- **AND** no enrollment property is supplied locally
- **WHEN** the public flag getter evaluates "beta-feature" with remote fallback enabled
- **THEN** the flag should resolve locally from the release condition
- **AND** no remote evaluation request should be made

#### Scenario: Local-only evaluation leaves missing enrollment and its dependency unresolved (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and a release condition matching everyone
- **AND** another active flag "dependent" requires "beta-feature" to evaluate to true
- **WHEN** a local-only snapshot is evaluated without the enrollment property
- **THEN** neither flag should have a resolved value and no remote evaluation request should be made
- **AND** their unresolved reasons should be `missing_context` and `unresolved_dependency` respectively

#### Scenario Outline: Experience continuity retains precedence over enrollment (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true` and experience continuity enabled
- **WHEN** a local-only snapshot is evaluated with person properties <properties>
- **THEN** the flag should remain unresolved with reason `experience_continuity`
- **AND** no remote evaluation request should be made

Examples:
| properties                                 |
| {}                                         |
| {"$feature_enrollment/beta-feature":true}  |
| {"$feature_enrollment/beta-feature":false} |

#### Scenario: Missing enrollment does not inspect unsupported release conditions (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true`, experience continuity disabled, and a static-cohort release condition the local evaluator cannot resolve
- **WHEN** a local-only snapshot is evaluated without the enrollment property
- **THEN** the flag should remain unresolved with reason `missing_context`, not `unsupported_definition`
- **AND** no remote evaluation request should be made

#### Scenario Outline: Known enrollment bypasses unsupported release conditions (@server)
- **GIVEN** an active flag "beta-feature" has `feature_enrollment: true`, experience continuity disabled, and a static-cohort release condition the local evaluator cannot resolve
- **WHEN** the flag is evaluated with person property `$feature_enrollment/beta-feature` set to <value>
- **THEN** the flag should resolve to <value> without remote evaluation

Examples:
| value |
| true  |
| false |

#### Scenario: Unsupported group enrollment reports the definition cause (@server)
- **GIVEN** an active group-aggregated flag "beta-feature" has `feature_enrollment: true` and experience continuity disabled
- **AND** this evaluator's implementation cannot retain person context for that group-aggregated definition
- **WHEN** a local-only snapshot is evaluated with person property `$feature_enrollment/beta-feature` set to true
- **THEN** the flag should remain unresolved with reason `unsupported_definition`
- **AND** no remote evaluation request should be made

#### Scenario: Supported group enrollment does not require group context (@server)
- **GIVEN** an active group-aggregated flag "beta-feature" has `feature_enrollment: true` and experience continuity disabled
- **AND** this evaluator supports retaining person context for that definition
- **WHEN** the flag is evaluated without a group key or group properties and with person property `$feature_enrollment/beta-feature` set to true
- **THEN** the flag should resolve to true without remote evaluation

#### Scenario: Supported group enrollment reports missing person context (@server)
- **GIVEN** an active group-aggregated flag "beta-feature" has `feature_enrollment: true` and experience continuity disabled
- **AND** this evaluator supports retaining person context for that definition
- **AND** the matching group's enrollment property is true
- **WHEN** a local-only snapshot is evaluated without the person enrollment property
- **THEN** the flag should remain unresolved with reason `missing_context`
- **AND** no remote evaluation request should be made

#### Scenario: Group enrollment cannot override a person's opt-out (@server)
- **GIVEN** a downloaded group-aggregated definition for "beta-feature" has `feature_enrollment: true`
- **AND** the person property `$feature_enrollment/beta-feature` is false while the matching group's property is true
- **AND** remote evaluation, if needed, returns false for the person
- **WHEN** the public flag getter evaluates the flag with both person and group context
- **THEN** the returned flag value should be false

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

### Requirement: The config version selects the evaluator

The local evaluator SHALL choose how to evaluate each flag definition from its `filters.version`, by the version rule of contract 13.0.0 of the public rules v2 contract (`config_versions` in `contracts/feature_flag_rules_v2/registries/literals.json` in posthog-sdk-test-harness 1.42.0):

- absent, or a JSON number equal to `1`: config version 1, which the other requirements of this spec define. `filters.version` is also absent when `filters` itself is missing, `null` or not a JSON object;
- a JSON number equal to `2`, such as `2` or `2.0`: config version 2, which `flag-rules-v2-local-evaluation` defines, in an SDK that has that capability;
- any other value, such as another number, a string, a boolean or `null`: the flag is unsupported, and local evaluation is inconclusive with the reason `unsupported_definition`, whether or not the flag is active. A boolean is not a number here, so `true` is not `1`.

The SDK SHALL read `filters.version` before `active`. The config version 1 rules then return `false` for an inactive config version 1 flag, "Inactive config version 2 flags" in `flag-rules-v2-local-evaluation` decides an inactive config version 2 flag, and an inactive flag of any other version is unsupported, because the SDK cannot know what `active` means in that version.

The other requirements of this spec apply to config version 1 definitions only, except two: "Remote fallback carries known-absent keys" applies to every remote fallback request, and "A stable definition snapshot selects matching throughout local evaluation" applies to every evaluation pass, so a config version 2 flag is also evaluated with the definitions and the matching version of one snapshot. "Ordered evaluation of config version 2 flags" in `flag-rules-v2-local-evaluation` also names the property-matching and regular-expression requirements of this spec that decide how a config version 2 predicate compares values, and the differences it keeps. The SDK SHALL NOT evaluate a definition that is not config version 1 with the config version 1 rules, on any path: single reads, bulk reads, evaluated snapshots, payload reads, and the evaluation of a flag that another flag depends on. An SDK without `flag-rules-v2-local-evaluation` treats a config version 2 definition as unsupported, whether or not the flag is active.

A config version 1 condition whose `flag` filter names a definition that is not config version 1 SHALL make the dependent flag inconclusive with the reason `unsupported_definition`, as a dependency with no loaded definition does. This holds whether the named flag is active or not, and takes precedence over "Flag dependency filters compare evaluated flag values", whose rule that an inactive referenced definition resolves as `false` covers config version 1 referenced definitions only. The flags service does not send such a dependent: a config version 1 flag may not depend on a config version 2 flag, and the definitions feeds leave out a flag whose dependency they leave out.

Why: the config version 1 rules read a config version 2 document as a flag with no conditions and return `false` as a conclusive local result. That result also stops a remote fallback from replacing it.

#### Scenario Outline: The config version selects the evaluator (@server)
- **GIVEN** the definition of "checkout" has `filters.version` <version>
- **WHEN** "checkout" is evaluated locally
- **THEN** it is evaluated <outcome>

  | version | outcome |
  | absent | by the config version 1 rules |
  | `1` | by the config version 1 rules |
  | `2` | by the config version 2 evaluator, in an SDK that has one; otherwise it is inconclusive with the reason `unsupported_definition` |
  | `2.0` | by the config version 2 evaluator, in an SDK that has one; otherwise it is inconclusive with the reason `unsupported_definition` |
  | `3` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `"2"` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `null` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `true` | not at all: it is inconclusive with the reason `unsupported_definition` |

#### Scenario: An inactive flag of an unknown config version is unsupported (@server)
- **GIVEN** the inactive definition of "future-config-version" has `filters.version` 3
- **WHEN** "future-config-version" is read locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** no `$feature_flag_called` event claims config version 2 for it

#### Scenario: A config version 2 document never reaches the config version 1 rules (@server)
- **GIVEN** an SDK without a config version 2 evaluator holds a definition of "layout-preview" with `filters.version` 2 and no `groups`
- **WHEN** "layout-preview" is read
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the read does not return `false` as a local result

#### Scenario: A config version 1 flag that depends on a config version 2 flag is inconclusive (@server)
- **GIVEN** the config version 1 flag "legacy-dependent" has a condition with a `flag_evaluates_to` filter on the config version 2 flag "layout-preview"
- **WHEN** "legacy-dependent" is evaluated locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** "layout-preview" is not evaluated with the config version 1 rules

### Requirement: Config version 1 dates use the project's timezone

For a config version 1 flag, the effective timezone of "Date criteria compare normalized instants in the effective timezone" SHALL be the definitions snapshot's project timezone when the SDK knows it, as "Definition snapshots retain the project's timezone" in `flag-definition-loader` defines. An unknown timezone is not available to the evaluator, so config version 1 results do not change and no criterion becomes inconclusive for lack of one.

Why: the flags service reads these dates in the project's timezone, so a local result read in another timezone can differ from the remote one near a boundary. Config version 1 has no fallback for this today, and adding one would send remote requests for every date flag of a project whose server does not send the timezone yet.

#### Scenario Outline: A config version 1 date without an offset uses the feed's timezone (@server)
- **GIVEN** the definitions feed has <timezone>
- **AND** the config version 1 flag "launch-window" has one condition: "signed_up_at" `is_date_before` "2024-03-31"
- **WHEN** it is evaluated locally with person property "signed_up_at" equal to "2024-03-30T23:30:00Z"
- **THEN** the result is <result>, which without a known timezone is the result from before the feed carried one
- **AND** no remote evaluation request is sent

  | timezone | result |
  | `timezone` "Europe/Oslo" | `false`, because midnight on March 31 in Oslo is "2024-03-30T23:00:00Z" |
  | no `timezone` | `true` |
  | `timezone` "Mars/Olympus_Mons", which the runtime cannot resolve | `true` |

